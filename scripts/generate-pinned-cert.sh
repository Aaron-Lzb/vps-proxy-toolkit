#!/usr/bin/env bash

# Generate a new ECDSA P-256 key and self-signed leaf certificate for Hysteria2.
set -euo pipefail

if [[ $# -ne 1 || $1 != /* || $1 == */ ]]; then
  printf 'Usage: bash scripts/generate-pinned-cert.sh /absolute/new-directory\n' >&2
  exit 1
fi

directory=$1
umask 077
if ! mkdir -- "${directory}"; then
  printf 'Choose a new directory under a trusted parent. Existing files were preserved.\n' >&2
  exit 1
fi

cleanup() {
  rm -f -- "${directory}/cert.pem" "${directory}/key.pem"
  rmdir -- "${directory}"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 \
  -nodes -days 365 -subj /CN=proxy.invalid \
  -addext basicConstraints=critical,CA:FALSE -addext extendedKeyUsage=serverAuth \
  -addext subjectAltName=DNS:proxy.invalid \
  -keyout "${directory}/key.pem" -out "${directory}/cert.pem"
openssl x509 -in "${directory}/cert.pem" -noout -fingerprint -sha256

trap - EXIT HUP INT TERM
