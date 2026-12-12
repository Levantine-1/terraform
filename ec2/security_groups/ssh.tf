resource "aws_security_group" "sg_ssh" {
  # Make sure the name of the security groups are added to the variables file under terraform/ec2/instances/variables.tf
  name        = "ssh"
  description = "SSH Traffic"

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    # The house's public IP. It is dynamic: when it changes, SSH from `service`
    # to the bastion times out, which is how levantine-ssl-renew silently
    # stopped deploying certs to the bastion (Dec 2026, 24.4.63.140 -> this).
    cidr_blocks = ["76.133.223.238/32"]
    description = "House internet"
  }

  egress {
    from_port       = 0
    to_port         = 0
    protocol        = "-1"
    cidr_blocks     = ["0.0.0.0/0"]
  }
}