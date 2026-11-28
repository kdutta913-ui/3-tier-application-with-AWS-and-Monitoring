locals {
  services = ["backend", "frontend", "ai"]
}

resource "aws_ecr_repository" "ems" {
  for_each = toset(local.services)

  name = "ems-${each.key}"

  # Same rule as our CI: a tag (commit SHA) can never be overwritten.
  image_tag_mutability = "IMMUTABLE"

  # AWS scans every pushed image for known vulnerabilities.
  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

# Cost control: keep only the 20 most recent images per repo.
resource "aws_ecr_lifecycle_policy" "ems" {
  for_each   = aws_ecr_repository.ems
  repository = each.value.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 20 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 20
      }
      action = { type = "expire" }
    }]
  })
}
