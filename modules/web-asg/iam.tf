# Rôle porté par les instances : identifiants temporaires fournis par AWS,
# jamais de clé d'accès stockée sur la machine.

# 1. Qui peut endosser le rôle : le service EC2 (pour le compte de l'instance)
data "aws_iam_policy_document" "ec2_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "instance" {
  name               = "${var.name}-web-instance"
  assume_role_policy = data.aws_iam_policy_document.ec2_trust.json
}

# 2. Ce que le rôle peut faire : être géré par SSM (Session Manager, sans SSH)
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# 3. L'enveloppe qui permet d'attacher le rôle à une instance
resource "aws_iam_instance_profile" "instance" {
  name = "${var.name}-web-instance"
  role = aws_iam_role.instance.name
}
