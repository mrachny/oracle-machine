resource "oci_core_instance" "agent_host" {
  compartment_id      = var.compartment_ocid
  availability_domain = "RkJG:IL-JERUSALEM-1-AD-1"
  display_name        = "free-vm"
  shape                = "VM.Standard.A1.Flex"

  shape_config {
    ocpus         = 4
    memory_in_gbs = 24
  }

  source_details {
    source_type             = "image"
    source_id                = "ocid1.image.oc1.il-jerusalem-1.aaaaaaaap6hkqtjqwwblgh2mxkhn6nfhbzw7d2huv2onmvxggn3od4nj67dq"
    boot_volume_size_in_gbs = 200
  }

  create_vnic_details {
    subnet_id        = oci_core_subnet.agent_host.id
    assign_public_ip = true
    display_name     = "vnc-free"
    hostname_label   = "vnc-free"
  }

  metadata = {
    ssh_authorized_keys = trimspace(file("${path.module}/files/ssh_authorized_key.pub"))
  }

  # ARM64/aarch64 (Ampere Altra) image — all container images used later
  # (n8n, langgraph-api, postgres, redis, bws CLI) must have arm64 builds.
}
