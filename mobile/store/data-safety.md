# Play Console Data safety form: draft answers

Draft for the owner to check against the app and the server before submitting.
"Collected" in Play's sense means sent off the phone, here to the shop's own
AI Billing server.

| Question | Draft answer |
|---|---|
| Does the app collect or share any of the required user data types? | Yes |
| Is all collected data encrypted in transit? | Yes (HTTPS only; release builds refuse plain HTTP) |
| Can users ask for their data to be deleted? | Yes, by writing to the support email in the privacy policy |

## Data types

| Data type | Collected | Shared | Optional? | Why |
|---|---|---|---|---|
| Personal info: Email address | Yes | No | Required | Account management (sign-in) |
| Personal info: Name | Yes | No | Optional | App functionality (customer names on bills) |
| Personal info: Phone number | Yes | No | Optional | App functionality (customer phone numbers, WhatsApp reminders) |
| Financial info: Purchase history | Yes | No | Required | App functionality (the shop's bills and payments) |
| Device or other IDs | Yes | No | Required | Account management and security (phone maker and model on sign-in, to list and sign out devices) |
| App activity, App info and performance | Check | Check | | Google's ML Kit (barcode scanning) may send usage and device info to Google. Check Google's current ML Kit data disclosure and answer this row from it. |

Not collected: location, contacts, photos or videos (camera frames stay on the
phone), messages, health, files, audio.

Customer names and phone numbers are the shop's records about its customers,
entered by staff. Answer them as collected so the form is on the safe side.
