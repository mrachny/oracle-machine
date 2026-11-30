provider "oci" {
  auth                = "ApiKey"
  config_file_profile = var.oci_profile
  region              = var.region
}
