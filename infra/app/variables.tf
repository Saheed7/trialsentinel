variable "region" {
  type    = string
  default = "us-east-1"
}

variable "instance_enabled" {
  description = "false: create registry, bucket and IAM only (push the image and data first)."
  type        = bool
  default     = false
}

variable "instance_type" {
  description = "8 GiB: API (2), Qdrant (1), Postgres (0.5), Redis and the OS fit with headroom."
  type        = string
  default     = "t3.large"
}

variable "image_tag" {
  description = "Tag of the API image in ECR to run, e.g. the git short SHA."
  type        = string
  default     = "latest"
}

variable "llm_provider" {
  type    = string
  default = "bedrock"
}

variable "llm_model" {
  type    = string
  default = "us.meta.llama3-1-8b-instruct-v1:0"
}

variable "judge_model" {
  type    = string
  default = "us.amazon.nova-micro-v1:0"
}

variable "compose_version" {
  description = "Docker Compose plugin release installed on the instance."
  type        = string
  default     = "v5.6.0"
}
