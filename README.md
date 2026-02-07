# service_failure_notify

## Purpose

`service_failure_notify` provides **automatic email notifications when a systemd service fails**.

It is designed for **infrastructure-level reliability** on the `obtuse` host, where silent failures are unacceptable. When a service enters the `failed` state, this system captures failure metadata and sends a structured email alert.

This project is intentionally small and explicit. It does one thing: **turn systemd failures into email alerts**.

---

## High-Level Design

There is **no global systemd failure hook** on Ubuntu that fires when *any* service fails. As a result, failure notifications must be wired **per service**.

This project implements a reusable, templated mechanism:

```
failed.service
   └── OnFailure=service-failure-notify@%n.service

service-failure-notify@.service
   └── notify-systemd-failures.sh <failed-unit>

notify-systemd-failures.sh
   └── python_email_notify.EmailSender → email
```

Key properties:

* Uses native systemd features (`OnFailure=` + templated units)
* Does not interfere with normal service execution
* Failure notifications are best-effort and **never block systemd**

---

## Repository Contents

```
service_failure_notify/
├── scripts/
│   └── notify-systemd-failures.sh
├── systemd/
│   └── service-failure-notify@.service
├── docs/
├── README.md
└── .gitignore
```

### scripts/notify-systemd-failures.sh

The notifier script executed when a service fails.

Responsibilities:

* Accept the failed unit name as an argument
* Collect failure metadata using `systemctl show` / `systemctl status`
* Source environment variables
* Send a single alert email

This script is expected to be installed to:

```
/home/obtuse/bin/notify-systemd-failures.sh
```

---

### systemd/service-failure-notify@.service

A **templated oneshot systemd unit** that invokes the notifier script.

Key behavior:

* `%i` expands to the failed unit name
* Not enabled directly
* Invoked automatically via `OnFailure=`

Installed location:

```
/etc/systemd/system/service-failure-notify@.service
```

---

## Dependency: PythonEmailNotify

Email delivery is handled by the shared Python package:

**PythonEmailNotify**
[https://github.com/killermelon1458/PythonEmailNotify](https://github.com/killermelon1458/PythonEmailNotify)

This project **does not vendor or modify** the email library. It depends on it being installed as a proper Python package.

### Required import

```python
from python_email_notify import EmailSender
```

### Why this matters

* systemd services run with a minimal environment
* relying on relative imports or repo-local paths will break
* PythonEmailNotify **must be installed** so it is importable system-wide

---

## Environment Variables (Required)

Email credentials are provided exclusively via environment variables.

Required variables:

```
OBTUSE_SMTP_SERVER
OBTUSE_SMTP_PORT
OBTUSE_EMAIL_USERNAME
OBTUSE_EMAIL_PASSWORD
OBTUSE_EMAIL_DEFAULT_RECIPIENT
```

### Root execution context

Failure notifications are triggered by systemd and typically run as **root**.

Therefore, credentials **must be readable by root**.

Canonical locations:

```
/home/obtuse/.config/obtuse/env     # user copy
/root/.config/obtuse/env            # root copy
```

Recommended permissions:

```
/root/.config/obtuse        700
/root/.config/obtuse/env    600
```

The notifier script explicitly sources this file.

---

## Installation

### 1. Install the notifier script

```bash
install -m 755 scripts/notify-systemd-failures.sh /home/obtuse/bin/notify-systemd-failures.sh
```

### 2. Install the systemd unit

```bash
install -m 644 systemd/service-failure-notify@.service /etc/systemd/system/service-failure-notify@.service
```

### 3. Reload systemd

```bash
systemctl daemon-reload
```

---

## Wiring a Service Into Notifications

Any service that should send an email on failure must explicitly opt in.

Edit the service:

```bash
systemctl edit <service>.service
```

Add:

```ini
[Unit]
OnFailure=service-failure-notify@%n.service
```

There is **no global fallback**. Each service must declare this.

---

## Testing

A minimal failure test:

```bash
systemctl start <service-that-exits-nonzero>.service
```

Expected behavior:

* Target service enters `failed`
* `service-failure-notify@<unit>.service` runs
* An email arrives containing:

  * unit name
  * failure result
  * exit code
  * systemd state

Verification commands:

```bash
systemctl status <unit>.service --no-pager
systemctl status service-failure-notify@<unit>.service --no-pager
journalctl -u service-failure-notify@<unit>.service --no-pager
```

---

## Design Principles

* systemd-first (no cron)
* Explicit wiring; no magic
* Best-effort notifications
* No secrets in repos
* Small, auditable surface area

This repository exists to make failures **visible**, not to hide complexity.
