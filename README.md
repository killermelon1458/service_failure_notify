# PiKVM Service Failure Notify

Email notifications for systemd service failures on **PiKVM**, implemented in a way that respects PiKVM’s **read‑only OS model**, avoids global Python installs, and cleanly integrates with native systemd semantics.

This project is intentionally boring, explicit, and infrastructure‑grade.

---

## What This Is

A small, reusable notification stack that sends **one email per service failure** using:

* systemd `OnFailure=` hooks
* a templated oneshot notifier unit
* a USB‑backed shell script
* a USB‑backed Python virtualenv
* a hardened, dependency‑free email library (`PythonEmailNotify`)

There is **no polling**, **no cron**, **no background daemon**, and **no global state**.

---

## What This Is Not

This project is **not**:

* A monitoring system
* A retry engine
* A mail queue
* A health checker
* A replacement for Prometheus / Alertmanager

It exists solely to make **service failures loud and visible** on a PiKVM appliance.

---

## Design Constraints (PiKVM‑Specific)

PiKVM has unique operational constraints that this project explicitly respects:

* Root filesystem is normally **read‑only**
* OS should be treated as an **appliance**, not a general server
* All mutable code and secrets live on **external USB storage**
* Global Python installs are discouraged

This implementation was built around those constraints from the start.

---

## High‑Level Architecture

```
<custom service>.service
   └── OnFailure=service-failure-notify@%n.service

service-failure-notify@.service   (systemd, OS-level)
   └── notify-systemd-failures.sh <failed-unit>

notify-systemd-failures.sh        (USB-backed)
   └── PythonEmailNotify (venv) → SMTP
```

Key properties:

* `%n` expands to the exact unit name that failed
* One failure → one email
* No scanning of global failure state
* The notifier itself never causes a failure cascade

---

## Repository Layout

```
service_failure_notify/
├── scripts/
│   └── notify-systemd-failures.sh
├── systemd/
│   └── service-failure-notify@.service
├── .venv/                       # USB-backed Python virtualenv
├── README.md
```

This repository is expected to live at:

```
/mnt/usb/git/service_failure_notify
```

Paths are **hard-coded intentionally** to avoid ambiguity under systemd.

---

## Components

### 1. systemd Notifier Unit

**Installed to:**

```
/etc/systemd/system/service-failure-notify@.service
```

```ini
[Unit]
Description=Notify on failure of %i

[Service]
Type=oneshot
ExecStart=/mnt/usb/git/service_failure_notify/scripts/notify-systemd-failures.sh %i
```

This unit:

* Is never enabled
* Is never started manually
* Runs only when triggered via `OnFailure=`

---

### 2. Notification Script

**Location:**

```
/mnt/usb/git/service_failure_notify/scripts/notify-systemd-failures.sh
```

Responsibilities:

* Accept the failed unit name as an argument
* Load email credentials from a USB‑backed env file
* Query systemd for failure metadata
* Send exactly one email

Important details:

* Uses an explicit Python interpreter from a virtualenv
* Auto‑exports env vars for child processes
* Always exits cleanly
* Never blocks systemd

---

### 3. Python Environment

**Virtualenv:**

```
/mnt/usb/git/service_failure_notify/.venv
```

**Dependency:**

* [`PythonEmailNotify`](https://github.com/killermelon1458/PythonEmailNotify)

Installed in **editable mode** so updates take effect immediately after `git pull`.

No global Python packages are installed on PiKVM.

---

### 4. Email Configuration

**Authoritative env file:**

```
/mnt/usb/scripts/pikvm_obtuse_watchdog.env
```

Used by both:

* the PiKVM watchdog
* this failure notification system

Variables:

```
OBTUSE_SMTP_SERVER
OBTUSE_SMTP_PORT
OBTUSE_EMAIL_USERNAME
OBTUSE_EMAIL_PASSWORD
OBTUSE_EMAIL_DEFAULT_RECIPIENT
```

Secrets remain USB‑scoped and are never written to the OS filesystem.

---

## Installing on PiKVM

### 1. Clone the repository

```
cd /mnt/usb/git
git clone <repo-url> service_failure_notify
```

### 2. Create the virtualenv

```
cd /mnt/usb/git/service_failure_notify
python3 -m venv .venv
```

### 3. Install PythonEmailNotify

```
. .venv/bin/activate
pip install -e /mnt/usb/git/PythonEmailNotify
deactivate
```

### 4. Install the systemd unit

```
rw
install -m 644 systemd/service-failure-notify@.service \
  /etc/systemd/system/service-failure-notify@.service
systemctl daemon-reload
ro
```

---

## Wiring a Custom Service into Notifications

All **user‑authored services** should opt in to failure notifications.

This is done with a drop‑in override (never by editing the base unit file).

```
systemctl edit <service>.service
```

Add:

```ini
[Unit]
OnFailure=service-failure-notify@%n.service
```

Then reload:

```
systemctl daemon-reload
```

---

## Example: Watchdog Service

The PiKVM watchdog service is wired as:

```
watchdog.service
  └── OnFailure=service-failure-notify@watchdog.service
```

If the watchdog fails:

* The notifier runs immediately
* One email is sent
* No retry loops occur

---

## Testing

The system was validated using an intentional failure service:

* Target service entered `failed`
* Notifier unit ran
* Email delivered
* Notifier exited cleanly
* No journal spam

The notification script was also tested manually outside systemd.

---

## Operational Rules

* All custom services must include `OnFailure=` wiring
* Vendor / PiKVM core services are not modified
* Notification logic must remain USB‑backed
* Root filesystem must return to read‑only after changes
* Silent failure is unacceptable

---

## Branching Model

This PiKVM‑specific implementation lives on the:

```
pikvm
```

branch.

The branch exists to:

* Allow PiKVM‑specific paths and constraints
* Avoid polluting generic Linux implementations
* Preserve appliance‑style assumptions

---

## License

MIT License.

---

**End of README**
