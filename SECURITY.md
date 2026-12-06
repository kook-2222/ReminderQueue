# Security Policy

## Supported versions
| Version | Supported |
|---|---|
| 1.x | Yes |

## Reporting a vulnerability
Please **do not** open a public issue. Use GitHub's private reporting:
**Security → Report a vulnerability** on this repository.

We aim to acknowledge reports within 7 days and to publish a fix or mitigation within 30 days
for confirmed issues.

## Scope notes
ReminderQueue stores reminder content in plain JSON inside the app's Application Support
directory, protected by the app sandbox and the device's data protection class.
Do not put secrets (tokens, passwords, account numbers) in reminder titles, bodies or `userInfo`:
notification content can be shown on the lock screen.
