# Terraform Study Guide — `main.tf` Walkthrough

This README breaks down every Terraform concept, keyword, and syntax pattern used in `main.tf` (and `variables.tf`) so you can use it as a study reference.

---

## Table of Contents

1. [High-Level Architecture](#high-level-architecture)
2. [HCL Syntax Basics](#hcl-syntax-basics)
3. [Block Types Used](#block-types-used)
   - [provider](#1-provider)
   - [variable](#2-variable)
   - [resource](#3-resource)
   - [data](#4-data-source)
4. [Keywords and Arguments Reference](#keywords-and-arguments-reference)
5. [Expressions and Functions](#expressions-and-functions)
6. [Resource-by-Resource Breakdown](#resource-by-resource-breakdown)
7. [How the Resources Connect](#how-the-resources-connect)

---

## High-Level Architecture

The config provisions:

```
SQS Queue  ──trigger──>  Lambda Function
                              │
                              └── IAM Role (with two policies attached)
                                    ├── AWSLambdaBasicExecutionRole (managed by AWS)
                                    └── Custom SQS read policy
```

Messages land in an **SQS queue**; a **Lambda function** is automatically triggered to process them. The Lambda's **IAM role** grants it permission to read from SQS and write CloudWatch logs.

---

## HCL Syntax Basics

Terraform uses **HCL (HashiCorp Configuration Language)**. Key syntax rules:

### Blocks

```hcl
block_type "label_1" "label_2" {
  argument = value
}
```

- **block_type** — what kind of thing you're defining (`provider`, `resource`, `data`, `variable`).
- **labels** — identify the block. `resource` blocks take two labels (type + name); `provider` takes one (provider name).
- **body** — key-value pairs (`argument = value`) and nested blocks inside `{ }`.

### Comments

```hcl
# This is a single-line comment
```

### Strings and Interpolation

```hcl
name = "sample-${var.environment}-queue"
```

- Double-quoted strings support `${ }` interpolation to embed expressions.
- `var.environment` references the value of a declared variable.

### Assignment Operator

```hcl
region = "ap-northeast-1"
```

The `=` sign assigns a value to an argument. Values can be strings, numbers, booleans, lists, or maps.

---

## Block Types Used

### 1. `provider`

```hcl
provider "aws" {
  region = "ap-northeast-1"
}
```

| Part | Meaning |
|------|---------|
| `provider` | Declares which cloud/service plugin Terraform should download and use. |
| `"aws"` | The provider name — tells Terraform to use the AWS provider. |
| `region` | Provider-specific argument — which AWS region to target. |

**Key concept:** Providers are plugins. Terraform downloads the AWS provider binary, which knows how to call AWS APIs to create, read, update, and delete resources.

---

### 2. `variable`

*(from `variables.tf`)*

```hcl
variable "environment" {
  description = "Deployment environment (stag or prod)"
  type        = string
  default     = "stag"
}
```

| Argument | Meaning |
|----------|---------|
| `variable` | Declares an input variable — a parameter for the config. |
| `"environment"` | The variable's name. Referenced elsewhere as `var.environment`. |
| `description` | Human-readable explanation (shown in `terraform plan` prompts and docs). |
| `type` | Constrains the value. `string` means it must be text. Other types: `number`, `bool`, `list(...)`, `map(...)`, `object({...})`. |
| `default` | Fallback value if the caller doesn't provide one. Without this, Terraform prompts for it. |

**How to override at runtime:**

```bash
terraform apply -var="environment=prod"
# or via a .tfvars file
# or via the TF_VAR_environment env variable
```

---

### 3. `resource`

```hcl
resource "aws_sqs_queue" "sample-env-sqs" {
  name = "sample-${var.environment}-queue"
  ...
}
```

| Part | Meaning |
|------|---------|
| `resource` | Tells Terraform to **create and manage** an infrastructure object. |
| `"aws_sqs_queue"` | **Resource type** — `aws` is the provider prefix, `sqs_queue` is the specific AWS resource. |
| `"sample-env-sqs"` | **Local name** — used only within Terraform to reference this resource (e.g., `aws_sqs_queue.sample-env-sqs.arn`). This is NOT the name in AWS. |
| arguments inside `{ }` | Configuration for the resource (name, size, timeout, etc.). |

**Key concept:** Each `resource` block maps to one real infrastructure object. Terraform tracks it in its **state file** and manages its full lifecycle (create, update, destroy).

---

### 4. `data` (Data Source)

```hcl
data "aws_iam_policy" "lambda-basic-execution" {
  name = "AWSLambdaBasicExecutionRole"
}
```

| Part | Meaning |
|------|---------|
| `data` | **Reads** existing infrastructure — does NOT create anything. |
| `"aws_iam_policy"` | The type of data to look up. |
| `"lambda-basic-execution"` | Local name for referencing: `data.aws_iam_policy.lambda-basic-execution.arn`. |

**`resource` vs `data`:**

| | `resource` | `data` |
|---|---|---|
| Creates things? | Yes | No — read-only lookup |
| Managed by Terraform? | Yes (in state) | No (just fetches info) |
| Destroyed on `terraform destroy`? | Yes | No |

Use `data` when you need to reference something that already exists (like an AWS-managed policy).

---

## Keywords and Arguments Reference

### Common Arguments Across Resources

| Argument | Used In | Meaning |
|----------|---------|---------|
| `name` | SQS, IAM role, IAM policy, Lambda | The actual name of the resource in AWS. |
| `tags` | SQS, Lambda | Key-value metadata attached to the AWS resource (useful for billing, filtering). |
| `arn` (as output) | Referenced throughout | **Amazon Resource Name** — a globally unique identifier for any AWS resource. |

### SQS-Specific Arguments

| Argument | Value | Meaning |
|----------|-------|---------|
| `visibility_timeout_seconds` | `60` | After a consumer reads a message, it becomes invisible for 60s. If not deleted in time, it reappears for retry. |
| `max_message_size` | `1024` | Maximum message body size in bytes (1 KB here). AWS max is 262,144 (256 KB). |
| `message_retention_seconds` | `86400` | Messages are kept for 24 hours (86400s) before being automatically deleted. AWS max is 14 days. |

### IAM-Specific Concepts

| Keyword/Argument | Meaning |
|------------------|---------|
| `assume_role_policy` | **Trust policy** — defines WHO can assume this role. Here it allows the Lambda service. |
| `policy` | **Permissions policy** — defines WHAT actions the role can perform. |
| `jsonencode({...})` | Converts an HCL map to a JSON string (IAM policies must be JSON). |
| `Version` | IAM policy language version. Always `"2012-10-17"` (this is the current version, not a date you change). |
| `Statement` | A list of permission rules. Each statement has `Effect`, `Action`, `Principal`, and/or `Resource`. |
| `Effect` | `"Allow"` or `"Deny"`. |
| `Action` | The API actions being granted (e.g., `"sqs:ReceiveMessage"`). |
| `Principal` | Who is allowed. `Service = "lambda.amazonaws.com"` means the AWS Lambda service itself. |
| `Resource` | Which specific AWS resource(s) the permission applies to. |

### `aws_iam_role_policy_attachment`

```hcl
resource "aws_iam_role_policy_attachment" "sample-env-lambda-basic-attachment" {
  role       = aws_iam_role.sample-env-lambda-role.name
  policy_arn = data.aws_iam_policy.lambda-basic-execution.arn
}
```

This **glues** a policy to a role. It takes two arguments:
- `role` — the role name to attach to.
- `policy_arn` — the ARN of the policy to attach.

### Lambda-Specific Arguments

| Argument | Value | Meaning |
|----------|-------|---------|
| `filename` | `data.archive_file...output_path` | Path to the deployment package (a .zip file). |
| `source_code_hash` | `...output_base64sha256` | Hash of the zip. Terraform uses this to detect when code changes and needs redeployment. |
| `function_name` | `"sample-stag-lambda"` | Name of the function in AWS. |
| `role` | `aws_iam_role...arn` | The IAM role the function assumes when it runs. |
| `handler` | `"handler.handler"` | Entry point: `<filename_without_ext>.<function_name>` — so `handler.py` → function `handler()`. |
| `runtime` | `"python3.11"` | Language runtime. |
| `memory_size` | `128` | Memory in MB allocated to the function (also scales CPU proportionally). |
| `package_type` | `"Zip"` | Deployment format. Alternative is `"Image"` (container). |
| `timeout` | `30` | Max execution time in seconds before AWS kills the invocation. |

### Event Source Mapping

```hcl
resource "aws_lambda_event_source_mapping" "sample-env-sqs-trigger" {
  event_source_arn = aws_sqs_queue.sample-env-sqs.arn
  function_name    = aws_lambda_function.sample-env-lambda.arn
  batch_size       = 1
  enabled          = true
}
```

| Argument | Meaning |
|----------|---------|
| `event_source_arn` | The source that triggers the Lambda (SQS queue ARN here). |
| `function_name` | Which Lambda to invoke. |
| `batch_size` | Number of messages to send per invocation. `1` = one message at a time. |
| `enabled` | Whether the trigger is active. |

---

## Expressions and Functions

| Expression | Example | Meaning |
|------------|---------|---------|
| `var.<name>` | `var.environment` | Reads the value of an input variable. |
| `"${...}"` | `"sample-${var.environment}-queue"` | **String interpolation** — embeds an expression inside a string. |
| `jsonencode()` | `jsonencode({Version = ...})` | Built-in function that converts an HCL value to a JSON string. |
| `path.module` | `"${path.module}/lambda.zip"` | Built-in reference to the filesystem path of the current module (the directory containing `main.tf`). |
| `<type>.<name>.<attribute>` | `aws_sqs_queue.sample-env-sqs.arn` | References an **attribute** exported by another resource. Terraform resolves this at plan/apply time. |
| `data.<type>.<name>.<attr>` | `data.aws_iam_policy.lambda-basic-execution.arn` | Same as above but for data sources. |

---

## Resource-by-Resource Breakdown

| # | Block | Type | What It Does |
|---|-------|------|-------------|
| 1 | `provider "aws"` | provider | Configures the AWS plugin to target `ap-northeast-1` (Tokyo). |
| 2 | `resource "aws_sqs_queue"` | resource | Creates an SQS queue with 1 KB max message size and 24-hour retention. |
| 3 | `data "aws_iam_policy"` | data | Looks up the existing AWS-managed `AWSLambdaBasicExecutionRole` policy (grants CloudWatch Logs access). |
| 4 | `resource "aws_iam_role"` | resource | Creates an IAM role that Lambda can assume (`sts:AssumeRole`). |
| 5 | `resource "aws_iam_policy"` | resource | Creates a custom policy allowing `sqs:ReceiveMessage`, `sqs:DeleteMessage`, `sqs:GetQueueAttributes` on the queue. |
| 6 | `resource "aws_iam_role_policy_attachment"` (x2) | resource | Attaches both policies (basic execution + SQS) to the Lambda role. |
| 7 | `data "archive_file"` | data | Generates a placeholder `.zip` with a no-op Python handler (real code deployed separately). |
| 8 | `resource "aws_lambda_function"` | resource | Creates the Lambda function running Python 3.11, 128 MB memory, 30s timeout. |
| 9 | `resource "aws_lambda_event_source_mapping"` | resource | Wires SQS to Lambda — each new message triggers the function. |

---

## How the Resources Connect

```
variables.tf
  └── var.environment ──> used in names everywhere ("sample-stag-*")

aws_sqs_queue.sample-env-sqs
  ├── .arn ──> aws_iam_policy (SQS policy Resource field)
  ├── .arn ──> aws_lambda_event_source_mapping (event_source_arn)
  └── tags use var.environment

aws_iam_role.sample-env-lambda-role
  ├── .name ──> both aws_iam_role_policy_attachment resources
  └── .arn  ──> aws_lambda_function (role)

data.aws_iam_policy.lambda-basic-execution
  └── .arn ──> aws_iam_role_policy_attachment (basic)

aws_iam_policy.sample-env-lambda-sqs-policy
  └── .arn ──> aws_iam_role_policy_attachment (sqs)

data.archive_file.lambda-placeholder
  ├── .output_path         ──> aws_lambda_function (filename)
  └── .output_base64sha256 ──> aws_lambda_function (source_code_hash)

aws_lambda_function.sample-env-lambda
  └── .arn ──> aws_lambda_event_source_mapping (function_name)
```

Terraform automatically builds a **dependency graph** from these references and creates resources in the right order (e.g., the IAM role is created before the Lambda that needs it).

---

## Quick Reference: Terraform Commands

```bash
terraform init      # Download provider plugins
terraform plan      # Preview what will be created/changed/destroyed
terraform apply     # Execute the plan (creates real AWS resources)
terraform destroy   # Tear down everything managed by this config
terraform fmt       # Auto-format .tf files
terraform validate  # Check syntax without calling AWS
```