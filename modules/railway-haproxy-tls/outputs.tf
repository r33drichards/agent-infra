output "endpoints" {
  value = {
    for k, p in railway_tcp_proxy.haproxy :
    k => "https://${p.domain}:${p.proxy_port}/mcp"
  }
  description = "Public TCP-proxy endpoints per instance. Point each instance's DNS name (see the cloudflare-cert-delivery module) at the proxy domain shown here."
}
