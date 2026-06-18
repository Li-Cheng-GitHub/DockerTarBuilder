#!/usr/bin/env bash
#
# Shared functions for DockerTarBuilder workflows.
# Source this file to reuse logic across workflows and tests.

# Sanitize a Docker image reference into a safe filename component.
#   nginx/alpine:latest  ->  nginx_alpine_latest
sanitize_image_name() {
  local image="$1"
  local sanitized="${image//\//_}"
  sanitized="${sanitized//:/_}"
  echo "$sanitized"
}

# Parse a comma-separated list of Docker image names into
# a newline-separated list (trimming whitespace around each entry).
parse_image_list() {
  local input="$1"
  IFS=',' read -r -a image_array <<< "$input"
  for image in "${image_array[@]}"; do
    # trim leading/trailing whitespace
    image="$(echo -e "${image}" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    if [[ -n "$image" ]]; then
      echo "$image"
    fi
  done
}

# Build the tar.gz filename for a given image and platform suffix.
#   build_tar_filename "nginx:latest" "amd64"  ->  nginx_latest-amd64.tar.gz
build_tar_filename() {
  local image="$1"
  local platform_suffix="$2"
  local sanitized
  sanitized="$(sanitize_image_name "$image")"
  echo "${sanitized}-${platform_suffix}.tar.gz"
}

# Map a friendly platform name to the Docker --platform flag value.
#   platform_flag "amd64"  ->  linux/amd64
#   platform_flag "arm64"  ->  linux/arm64
#   platform_flag "arm32"  ->  linux/arm/v7
platform_flag() {
  local platform="$1"
  case "$platform" in
    amd64) echo "linux/amd64" ;;
    arm64) echo "linux/arm64" ;;
    arm32) echo "linux/arm/v7" ;;
    *)     echo "unknown"; return 1 ;;
  esac
}

# Generate a release name in the Asia/Shanghai timezone.
generate_release_name() {
  TZ="Asia/Shanghai" date +'%Y-%m-%d %H:%M Build'
}

# Pull, save, and gzip a single Docker image.
# Usage: pull_and_package <image> <platform_suffix> [output_dir]
pull_and_package() {
  local image="$1"
  local platform_suffix="$2"
  local output_dir="${3:-.}"
  local platform
  platform="$(platform_flag "$platform_suffix")" || return 1

  local sanitized
  sanitized="$(sanitize_image_name "$image")"
  local tar_file="${output_dir}/${sanitized}-${platform_suffix}.tar"
  local gz_file="${tar_file}.gz"

  docker pull "${image}" --platform "${platform}" || return 1
  docker save "${image}" -o "${tar_file}" || return 1
  gzip -c "${tar_file}" > "${gz_file}" || return 1
  rm -f "${tar_file}"
  echo "${gz_file}"
}

# Validate that a Docker image reference looks syntactically reasonable.
# Returns 0 if valid, 1 otherwise.
validate_image_ref() {
  local image="$1"
  if [[ -z "$image" ]]; then
    return 1
  fi
  # Very basic check: must not contain spaces or special shell chars
  if [[ "$image" =~ [[:space:]] ]]; then
    return 1
  fi
  # Must match a basic docker image pattern (library/image:tag or image:tag)
  if [[ "$image" =~ ^[a-zA-Z0-9][a-zA-Z0-9._/-]*(:[a-zA-Z0-9._-]+)?$ ]]; then
    return 0
  fi
  return 1
}
