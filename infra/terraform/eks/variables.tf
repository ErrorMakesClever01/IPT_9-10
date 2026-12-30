# THE SWITCH: which servers the cluster runs on. Exactly one "default" line is active.
# Change it here and not with -var: the 12 AM clean-up job uses a copy of these files.
# Changing the type on a running cluster replaces the node, so do it only before you create the cluster.
variable "nodes" {
  description = "Server type and how many of them."
  type        = object({ type = string, count = number })

  default = { type = "t3.small", count = 2 } # 2 x 11 pods, in 2 zones: the shop stays open if one node fails
  # default = { type = "m7i-flex.large", count = 1 } # 2 vCPU, 8 GB, 29 pods, about twice the node price, and no spare node
  # t3.large is not on the Free plan list of this account, so AWS will probably refuse it.
}
