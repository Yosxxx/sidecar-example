import os
import psycopg2 
from mitmproxy import http

DIRECTION = os.environ.get("LOG_DIRECTION", "TRAFFIC")
MAX_BODY = 4096

# --- Database Connection Logic ---
DB_CONFIG = {
    "host": os.environ["DB_HOST"],
    "database": os.environ["DB_NAME"],
    "user": os.environ["DB_USER"],
    "password": os.environ["DB_PASS"], 
    "port": int(os.environ.get("DB_PORT", 5432)) 
}

def save_to_db(direction, method, url, status, req_body, resp_body):
    try:
        conn = psycopg2.connect(**DB_CONFIG)
        cur = conn.cursor()
        
        # We use %s to prevent SQL injection
        query = """
            INSERT INTO traffic_logs (direction, method, url, status_code, request_body, response_body)
            VALUES (%s, %s, %s, %s, %s, %s)
        """
        cur.execute(query, (direction, method, url, status, req_body, resp_body))
        
        conn.commit()
        cur.close()
        conn.close()
    except Exception as e:
        print(f"--- DB ERROR: {e} ---", flush=True)

def _decode(content: bytes) -> str:
    if not content:
        return ""
    try:
        # Decodes the full content without slicing
        return content.decode("utf-8")
    except UnicodeDecodeError:
        return f"<{len(content)} bytes binary>"

def request(flow: http.HTTPFlow) -> None:
    # We keep your existing print logic for console visibility
    print(f"\n===== [{DIRECTION}] REQUEST =====\n...", flush=True)

def response(flow: http.HTTPFlow) -> None:
    resp = flow.response
    if resp is None:
        return

    # 1. Your existing Print Logic
    print(f"\n===== [{DIRECTION}] RESPONSE =====\n...", flush=True)

    # 2. Append to Postgres
    save_to_db(
        direction=DIRECTION,
        method=flow.request.method,
        url=flow.request.pretty_url,
        status=resp.status_code,
        req_body=_decode(flow.request.get_content()),
        resp_body=_decode(resp.get_content())
    )