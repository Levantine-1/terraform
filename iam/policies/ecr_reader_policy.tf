# Image pulls for the Docker hosts and the DataGateway cluster
# (ansible nginx-proxyContainers/downloadDockerImage.yml,
# dataGateway/dataGatewayK8Configs.yml). Replaces the eleven per-app
# terraform_<app> keys those pulls used until 2026-12-18. Read-only; the
# key is owned and rotated by Vault (aws/static-creds/ecr_reader).
resource "aws_iam_policy" "ecr_reader_policy" {
  name        = "ecr_reader_policy"
  description = "Pull images from every ECR repository in this account"
  policy      = <<EOF2
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": ["ecr:GetAuthorizationToken"],
            "Resource": "*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "ecr:BatchGetImage",
                "ecr:GetDownloadUrlForLayer",
                "ecr:BatchCheckLayerAvailability",
                "ecr:DescribeImages",
                "ecr:DescribeRepositories",
                "ecr:ListImages"
            ],
            "Resource": "arn:aws:ecr:us-west-2:975050308029:repository/*"
        }
    ]
}
EOF2
}

variable "groups_in_ecr_reader_policy" {
  description = "List of groups to attach this policy to."
  type        = list(string)
  default     = ["ecr_reader_group"]
}

resource "aws_iam_group_policy_attachment" "ecr_reader_policy_group_attachment" {
  for_each = { for group in var.groups_in_ecr_reader_policy : group => group }
    group      = each.value
    policy_arn = aws_iam_policy.ecr_reader_policy.arn
}
