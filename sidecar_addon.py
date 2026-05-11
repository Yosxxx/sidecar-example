"""mitmproxy addon: log full HTTP request/response to stdout.

Used by both the ingress (reverse-proxy) and egress (forward-proxy)
mitmdump instances in the sidecar container.
"""
import os

from mitmproxy import http

DIRECTION = os.environ.get("LOG_DIRECTION", "TRAFFIC")
MAX_BODY = 4096  # truncate big bodies in logs


def _decode(content: bytes) -> str:
    if not content:
        return ""
    try:
        text = content.decode("utf-8")
    except UnicodeDecodeError:
        return f"<{len(content)} bytes binary>"
    if len(text) > MAX_BODY:
        return text[:MAX_BODY] + f"... <truncated, total {len(text)} chars>"
    return text


def request(flow: http.HTTPFlow) -> None:
    req = flow.request
    headers = "\n".join(f"  {k}: {v}" for k, v in req.headers.items())
    print(
        f"\n===== [{DIRECTION}] REQUEST =====\n"
        f"{req.method} {req.pretty_url}\n"
        f"{headers}\n"
        f"--- body ---\n"
        f"{_decode(req.get_content() or b'')}\n"
        f"================================",
        flush=True,
    )


def response(flow: http.HTTPFlow) -> None:
    resp = flow.response
    if resp is None:
        return
    headers = "\n".join(f"  {k}: {v}" for k, v in resp.headers.items())
    print(
        f"\n===== [{DIRECTION}] RESPONSE =====\n"
        f"{flow.request.method} {flow.request.pretty_url} -> {resp.status_code}\n"
        f"{headers}\n"
        f"--- body ---\n"
        f"{_decode(resp.get_content() or b'')}\n"
        f"=================================",
        flush=True,
    )
