# Take over what was made by hand, instead of creating it again.
# Each block runs only if its ID is filled in terraform.tfvars (for_each over 0 or 1 item).
# After the first successful apply these blocks do nothing more; they can stay.

import {
  for_each = toset(compact([var.existing.vpc]))
  to       = aws_vpc.main
  id       = each.value
}
import {
  for_each = toset(compact([var.existing.igw]))
  to       = aws_internet_gateway.main
  id       = each.value
}
import {
  for_each = var.existing.subnets
  to       = aws_subnet.all[each.key]
  id       = each.value
}
import {
  for_each = toset(compact([var.existing.public_rt]))
  to       = aws_route_table.public
  id       = each.value
}
import {
  # association ID format: subnet-id/route-table-id
  for_each = var.existing.public_rt == "" ? {} : { for k, id in var.existing.subnets : k => id if var.subnets[k].public }
  to       = aws_route_table_association.public[each.key]
  id       = "${each.value}/${var.existing.public_rt}"
}
import {
  for_each = toset(compact([var.existing.app_sg]))
  to       = aws_security_group.app
  id       = each.value
}
import {
  for_each = toset(compact([var.existing.db_sg]))
  to       = aws_security_group.db
  id       = each.value
}
import {
  for_each = toset(compact([var.existing.db_subnet_group]))
  to       = aws_db_subnet_group.main
  id       = each.value
}
import {
  for_each = toset(compact([var.existing.db]))
  to       = aws_db_instance.main
  id       = each.value
}
import {
  for_each = toset(compact([var.existing.jenkins_role]))
  to       = aws_iam_role.jenkins
  id       = each.value
}
import {
  for_each = toset(compact([var.existing.instance_profile]))
  to       = aws_iam_instance_profile.jenkins
  id       = each.value
}
import {
  for_each = toset(compact([var.existing.server]))
  to       = aws_instance.jenkins
  id       = each.value
}
