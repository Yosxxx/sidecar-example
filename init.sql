-- DDL to create the traffic logs table
CREATE TABLE IF NOT EXISTS traffic_logs (
    id SERIAL PRIMARY KEY,
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    direction VARCHAR(10),   -- INBOUND or OUTBOUND
    method VARCHAR(10),      -- GET, POST, etc.
    url TEXT,
    status_code INTEGER,
    request_body TEXT,
    response_body TEXT
);