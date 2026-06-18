#!/usr/bin/env bats

# Unit tests for scripts/docker_tar_builder.sh

SCRIPT_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"

setup() {
  source "$SCRIPT_DIR/scripts/docker_tar_builder.sh"
}

# ---------- sanitize_image_name ----------

@test "sanitize_image_name: simple image without tag" {
  result="$(sanitize_image_name "alpine")"
  [ "$result" = "alpine" ]
}

@test "sanitize_image_name: image with latest tag" {
  result="$(sanitize_image_name "alpine:latest")"
  [ "$result" = "alpine_latest" ]
}

@test "sanitize_image_name: image with namespace and tag" {
  result="$(sanitize_image_name "nginx/alpine:latest")"
  [ "$result" = "nginx_alpine_latest" ]
}

@test "sanitize_image_name: image with deep namespace" {
  result="$(sanitize_image_name "registry.example.com/org/app:v1.2.3")"
  [ "$result" = "registry.example.com_org_app_v1.2.3" ]
}

@test "sanitize_image_name: image with multiple slashes" {
  result="$(sanitize_image_name "ghcr.io/owner/repo/image:tag")"
  [ "$result" = "ghcr.io_owner_repo_image_tag" ]
}

@test "sanitize_image_name: image with port in registry" {
  result="$(sanitize_image_name "localhost:5000/myimage:v1")"
  [ "$result" = "localhost_5000_myimage_v1" ]
}

@test "sanitize_image_name: busybox stable-glibc tag" {
  result="$(sanitize_image_name "busybox:stable-glibc")"
  [ "$result" = "busybox_stable-glibc" ]
}

@test "sanitize_image_name: vllm complex image name" {
  result="$(sanitize_image_name "vllm/vllm-openai:v0.6.4.post1")"
  [ "$result" = "vllm_vllm-openai_v0.6.4.post1" ]
}

# ---------- parse_image_list ----------

@test "parse_image_list: single image" {
  result="$(parse_image_list "alpine:latest")"
  [ "$result" = "alpine:latest" ]
}

@test "parse_image_list: two images comma-separated" {
  result="$(parse_image_list "alpine:latest,busybox:stable-glibc")"
  expected=$'alpine:latest\nbusybox:stable-glibc'
  [ "$result" = "$expected" ]
}

@test "parse_image_list: three images" {
  result="$(parse_image_list "alpine:latest,alpine/curl,busybox:stable-glibc")"
  expected=$'alpine:latest\nalpine/curl\nbusybox:stable-glibc'
  [ "$result" = "$expected" ]
}

@test "parse_image_list: trims whitespace around entries" {
  result="$(parse_image_list "  alpine:latest , busybox:stable-glibc  ")"
  expected=$'alpine:latest\nbusybox:stable-glibc'
  [ "$result" = "$expected" ]
}

@test "parse_image_list: skips empty entries from trailing comma" {
  result="$(parse_image_list "alpine:latest,busybox,")"
  expected=$'alpine:latest\nbusybox'
  [ "$result" = "$expected" ]
}

@test "parse_image_list: empty input returns nothing" {
  result="$(parse_image_list "")"
  [ -z "$result" ]
}

# ---------- build_tar_filename ----------

@test "build_tar_filename: amd64 platform" {
  result="$(build_tar_filename "alpine:latest" "amd64")"
  [ "$result" = "alpine_latest-amd64.tar.gz" ]
}

@test "build_tar_filename: arm64 platform" {
  result="$(build_tar_filename "nginx/alpine:latest" "arm64")"
  [ "$result" = "nginx_alpine_latest-arm64.tar.gz" ]
}

@test "build_tar_filename: arm32 platform" {
  result="$(build_tar_filename "busybox:stable-glibc" "arm32")"
  [ "$result" = "busybox_stable-glibc-arm32.tar.gz" ]
}

@test "build_tar_filename: complex registry image" {
  result="$(build_tar_filename "ghcr.io/owner/repo:v2.0" "amd64")"
  [ "$result" = "ghcr.io_owner_repo_v2.0-amd64.tar.gz" ]
}

# ---------- platform_flag ----------

@test "platform_flag: amd64 maps to linux/amd64" {
  result="$(platform_flag "amd64")"
  [ "$result" = "linux/amd64" ]
}

@test "platform_flag: arm64 maps to linux/arm64" {
  result="$(platform_flag "arm64")"
  [ "$result" = "linux/arm64" ]
}

@test "platform_flag: arm32 maps to linux/arm/v7" {
  result="$(platform_flag "arm32")"
  [ "$result" = "linux/arm/v7" ]
}

@test "platform_flag: unknown platform returns error" {
  run platform_flag "mips"
  [ "$status" -eq 1 ]
  [ "$output" = "unknown" ]
}

@test "platform_flag: empty input returns error" {
  run platform_flag ""
  [ "$status" -eq 1 ]
  [ "$output" = "unknown" ]
}

# ---------- validate_image_ref ----------

@test "validate_image_ref: simple image is valid" {
  run validate_image_ref "alpine"
  [ "$status" -eq 0 ]
}

@test "validate_image_ref: image with tag is valid" {
  run validate_image_ref "alpine:latest"
  [ "$status" -eq 0 ]
}

@test "validate_image_ref: namespaced image is valid" {
  run validate_image_ref "nginx/alpine:latest"
  [ "$status" -eq 0 ]
}

@test "validate_image_ref: registry with port is valid" {
  run validate_image_ref "registry.example.com/org/app:v1.2.3"
  [ "$status" -eq 0 ]
}

@test "validate_image_ref: empty string is invalid" {
  run validate_image_ref ""
  [ "$status" -eq 1 ]
}

@test "validate_image_ref: string with spaces is invalid" {
  run validate_image_ref "alpine latest"
  [ "$status" -eq 1 ]
}

@test "validate_image_ref: special chars are invalid" {
  run validate_image_ref 'alpine;rm -rf /'
  [ "$status" -eq 1 ]
}

@test "validate_image_ref: busybox stable-glibc tag is valid" {
  run validate_image_ref "busybox:stable-glibc"
  [ "$status" -eq 0 ]
}

@test "validate_image_ref: vllm complex name is valid" {
  run validate_image_ref "vllm/vllm-openai:v0.6.4.post1"
  [ "$status" -eq 0 ]
}

@test "validate_image_ref: alpine/curl without tag is valid" {
  run validate_image_ref "alpine/curl"
  [ "$status" -eq 0 ]
}

# ---------- generate_release_name ----------

@test "generate_release_name: output matches expected format" {
  result="$(generate_release_name)"
  [[ "$result" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}\ Build$ ]]
}

# ---------- Integration-style: end-to-end name building ----------

@test "end-to-end: parse list then build filenames for amd64" {
  images="$(parse_image_list "alpine:latest,busybox:stable-glibc")"
  filenames=()
  while IFS= read -r img; do
    filenames+=("$(build_tar_filename "$img" "amd64")")
  done <<< "$images"
  [ "${filenames[0]}" = "alpine_latest-amd64.tar.gz" ]
  [ "${filenames[1]}" = "busybox_stable-glibc-amd64.tar.gz" ]
}

@test "end-to-end: parse list then build filenames for arm64" {
  images="$(parse_image_list "nginx/alpine:latest,vllm/vllm-openai:v0.6.4.post1")"
  filenames=()
  while IFS= read -r img; do
    filenames+=("$(build_tar_filename "$img" "arm64")")
  done <<< "$images"
  [ "${filenames[0]}" = "nginx_alpine_latest-arm64.tar.gz" ]
  [ "${filenames[1]}" = "vllm_vllm-openai_v0.6.4.post1-arm64.tar.gz" ]
}

@test "end-to-end: validate before building filename" {
  image="alpine:latest"
  run validate_image_ref "$image"
  [ "$status" -eq 0 ]
  result="$(build_tar_filename "$image" "arm32")"
  [ "$result" = "alpine_latest-arm32.tar.gz" ]
}
