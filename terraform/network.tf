resource "oci_core_vcn" "agent_host" {
  compartment_id = var.compartment_ocid
  cidr_blocks    = ["10.0.0.0/16"]
  display_name   = "vcn-20261113-0948"
  dns_label      = "vcn11131001"
}

resource "oci_core_internet_gateway" "agent_host" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.agent_host.id
  display_name   = "Internet Gateway vcn-20261113-0948"
  enabled        = true
}

resource "oci_core_default_route_table" "agent_host" {
  manage_default_resource_id = oci_core_vcn.agent_host.default_route_table_id

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.agent_host.id
  }
}

# SSH (22) is restricted to the Tailscale CGNAT range (100.64.0.0/10) — tightened
# from the initial 0.0.0.0/0 baseline once `tailscale up` was confirmed working
# over SSH (see DISCOVERED.md).
resource "oci_core_default_security_list" "agent_host" {
  manage_default_resource_id = oci_core_vcn.agent_host.default_security_list_id

  egress_security_rules {
    destination      = "0.0.0.0/0"
    destination_type = "CIDR_BLOCK"
    protocol          = "all"
    stateless         = false
  }

  ingress_security_rules {
    source      = "100.64.0.0/10"
    source_type = "CIDR_BLOCK"
    protocol    = "6" # TCP
    stateless   = false

    tcp_options {
      min = 22
      max = 22
    }
  }

  ingress_security_rules {
    source      = "0.0.0.0/0"
    source_type = "CIDR_BLOCK"
    protocol    = "1" # ICMP
    stateless   = false

    icmp_options {
      type = 3
      code = 4
    }
  }

  ingress_security_rules {
    source      = "10.0.0.0/16"
    source_type = "CIDR_BLOCK"
    protocol    = "1" # ICMP
    stateless   = false

    icmp_options {
      type = 3
    }
  }
}

resource "oci_core_subnet" "agent_host" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.agent_host.id
  cidr_block                 = "10.0.0.0/24"
  display_name               = "subnet-20261113-0948"
  dns_label                  = "subnet11131001"
  route_table_id             = oci_core_default_route_table.agent_host.id
  security_list_ids          = [oci_core_default_security_list.agent_host.id]
  prohibit_public_ip_on_vnic = false
}
