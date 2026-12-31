variable "bundle_token" {
  type        = string
  sensitive   = true
  description = "Read token for the certificate bundle URLs (TLS_BUNDLE_TOKEN on both HAProxy services). Never commit a value. On Muse's VM it lives, mode 600, at ~/workspace/cert-renewal/state/bundle-token.txt; supply it at apply time, e.g. TF_VAR_bundle_token=\"$(cat ~/workspace/cert-renewal/state/bundle-token.txt)\"."
}
