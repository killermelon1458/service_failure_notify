#!/bin/bash
set -euo pipefail

# Load obtuse canonical environment
source /root/.config/obtuse/env
export PATH="/usr/bin:/bin"

HOSTNAME="$(hostname)"

# Get failed units
FAILED_UNITS=$(systemctl --failed --no-legend --plain | awk '{print $1}')

# No failures → no notification
[ -z "$FAILED_UNITS" ] && exit 0

BODY="Systemd reports failed services on ${HOSTNAME}:\n"

for unit in $FAILED_UNITS; do
    BODY+="\n--- ${unit} ---\n"
    BODY+="$(systemctl show "$unit" \
        -p ActiveState \
        -p SubState \
        -p Result \
        -p ExecMainCode \
        -p ExecMainStatus \
        -p NRestarts)"
done

python3 - <<EOF
from python_email_notify import EmailSender
import os

sender = EmailSender(
    smtp_server=os.getenv("OBTUSE_SMTP_SERVER"),
    port=os.getenv("OBTUSE_SMTP_PORT"),
    login=os.getenv("OBTUSE_EMAIL_USERNAME"),
    password=os.getenv("OBTUSE_EMAIL_PASSWORD"),
    default_recipient=os.getenv("OBTUSE_EMAIL_DEFAULT_RECIPIENT"),
)

sender.sendEmail(
    subject=f"🚨 systemd service failure on {os.uname().nodename}",
    body="""$BODY"""
)
EOF
