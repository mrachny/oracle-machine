variable "oci_profile" {
  description = "Profile name in ~/.oci/config created by `oci session authenticate`"
  type        = string
  default     = "DEFAULT"
}

variable "region" {
  description = "OCI region the free-tier tenancy/instance lives in"
  type        = string
}

variable "compartment_ocid" {
  description = "Compartment OCID that owns the instance (root compartment = tenancy OCID unless a sub-compartment was used)"
  type        = string
}

variable "ssh_public_key_path" {
  description = "Path to the local public key authorized for SSH on the instance"
  type        = string
  default     = "~/.ssh/oracle_agent_host.pub"
}
