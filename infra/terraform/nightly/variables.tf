variable "alert_email" {
  description = "Email for 'clean-up failed' alerts. Typed when you apply (or set TF_VAR_alert_email); never written in code."
  type        = string
}

variable "schedule" {
  description = "When the clean-up runs, in India time. Default: every night at 12:00 AM."
  type        = string
  default     = "cron(0 0 * * ? *)"
}

variable "enabled" {
  description = "false pauses the nightly run completely (to skip just one night, see README)."
  type        = bool
  default     = true
}

variable "terraform_version" {
  type    = string
  default = "1.17.3" # same version as on the laptop (terraform version): both work on the same state
}

variable "kubectl_version" {
  type    = string
  default = "v1.36.0" # within one minor version of the cluster (EKS 1.36)
}
