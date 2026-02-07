#!/bin/bash
set -euo pipefail

# -------------------------------
# Constants
# -------------------------------
VENV_PYTHON="/mnt/usb/git/service_failure_notify/.venv/bin/python"
ENV_FILE="/mnt/usb/scripts/pikvm_obtuse_watchdog.env"

# -------------------------------
# Arguments
# -------------------------------
FAILED_UNIT="${1:-}"

# If systemd somehow calls us without a unit, exit cleanly
[ -z "$FAILED_UNIT" ] && exit 0

# -------------------------------
# Load environment (email creds)
# -------------------------------
if [ -f "$ENV_FILE" ]; then
    # shellcheck disable=SC1090
    set -a          # auto-export all variables
    source "$ENV_FILE"
    set +a
else
    echo "WARN: env file not found: $ENV_FILE" >&2
    exit 0
fi

export PATH="/usr/bin:/bin"

HOSTNAME="$(hostname)"

# -------------------------------
# Collect failure metadata
# -------------------------------
BODY="Systemd reports a failed service on ${HOSTNAME}:\n\n"
BODY+="--- ${FAILED_UNIT} ---\n"
BODY+="$(systemctl show "$FAILED_UNIT" \
    -p ActiveState \
    -p SubState \
    -p Result \
    -p ExecMainCode \
    -p ExecMainStatus \
    -p NRestarts)"

# -------------------------------
# Send email (best-effort)
# -------------------------------
"$VENV_PYTHON" - <<EOF
from python_email_notify import EmailSender
import os

sender = EmailSender(
    smtp_server=os.getenv("OBTUSE_SMTP_SERVER"),
    port=int(os.getenv("OBTUSE_SMTP_PORT", "0")),
    login=os.getenv("OBTUSE_EMAIL_USERNAME"),
    password=os.getenv("OBTUSE_EMAIL_PASSWORD"),
    default_recipient=os.getenv("OBTUSE_EMAIL_DEFAULT_RECIPIENT"),
)

sender.sendEmail(
    subject=f"🚨 systemd service failure on {os.uname().nodename}",
    body="""$BODY"""
)
EOF

exit 0
