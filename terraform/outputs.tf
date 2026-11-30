output "instance_public_ip" {
  value = oci_core_instance.agent_host.public_ip
}

output "instance_private_ip" {
  value = oci_core_instance.agent_host.private_ip
}

output "instance_ocid" {
  value = oci_core_instance.agent_host.id
}
