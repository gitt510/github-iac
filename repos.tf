resource "github_repository" "this" {
  for_each = local.repos

  name       = each.key
  visibility = "public"
  archived   = false

  delete_branch_on_merge = true

  # Free on public repositories. advanced_security is left out: GitHub always
  # turns it on for public repositories and rejects setting it.
  security_and_analysis {
    secret_scanning {
      status = "enabled"
    }
    secret_scanning_push_protection {
      status = "enabled"
    }
  }

  # Deleting from locals archives the repo instead of destroying it.
  archive_on_destroy = true

  lifecycle {
    # Only name / visibility / archived / delete_branch_on_merge /
    # security_and_analysis are managed here. Everything else stays owned by the GitHub UI until it graduates
    # into locals.
    ignore_changes = [
      description,
      homepage_url,
      topics,
      has_issues,
      has_projects,
      has_wiki,
      has_discussions,
      is_template,
      allow_merge_commit,
      allow_squash_merge,
      allow_rebase_merge,
      allow_auto_merge,
      allow_update_branch,
      merge_commit_title,
      merge_commit_message,
      squash_merge_commit_title,
      squash_merge_commit_message,
      vulnerability_alerts,
      web_commit_signoff_required,
      pages,
    ]
  }
}

resource "github_repository_ruleset" "main" {
  for_each = {
    for name, repo in local.repos :
    name => repo
    if repo.protect_main
  }

  name        = "main"
  repository  = github_repository.this[each.key].name
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  rules {
    deletion                = true
    non_fast_forward        = true
    required_linear_history = true

    pull_request {
      required_approving_review_count = 0
    }
  }
}

# Separate from "main" so requiring checks and protecting main stay
# independent; GitHub applies every ruleset that targets the branch.
resource "github_repository_ruleset" "checks" {
  for_each = {
    for name, repo in local.repos :
    name => repo
    if length(repo.required_checks) > 0
  }

  name        = "checks"
  repository  = github_repository.this[each.key].name
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  rules {
    required_status_checks {
      dynamic "required_check" {
        for_each = each.value.required_checks
        content {
          context = required_check.value
        }
      }
    }
  }
}
