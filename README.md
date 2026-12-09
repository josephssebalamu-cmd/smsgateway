# BUY FROM LANGO SMS Gateway

BUY FROM LANGO is a Flutter Android SMS gateway and marketplace console for
buyers and sellers in the Lango region of Uganda. Users interact with the
marketplace over ordinary SMS, while this app receives their messages, manages
conversations, sends replies, and processes an outbound SMS queue.

The app uses Supabase for users, sessions, listings, orders, locations,
cooperatives, bulk demands, and SMS records.

## Features

### SMS marketplace

- Start a marketplace session by texting `BFL` or `BUYFROMLANGO`.
- Register users with a name, 4-digit PIN, district, subcounty, and parish/ward.
- Browse and search marketplace listings.
- Buy products or request a seller's contact number.
- Negotiate prices through SMS.
- Create listings with category, quantity, unit, price, location, byproducts,
  and phone-number privacy settings.
- Manage personal listings and delete them after PIN verification.
- Report inappropriate listings or accounts for admin review.
- View and register cooperatives.
- Post and browse bulk demands.
- Continue numbered menu conversations across multiple SMS messages.

### Android gateway

- Receives incoming SMS on the device.
- Normalizes Ugandan phone numbers, including `0`, `00`, and `+256` formats.
- Logs inbound and outbound SMS with session and gateway-phone metadata.
- Sends replies immediately or queues failed/pending messages for retry.
- Polls Supabase for outbound work every 15 seconds, with backoff after errors.
- Processes up to five queued messages per poll.
- Supports foreground/background execution and dual-SIM subscription discovery.
- Starts background polling when the app launches and resumes it when network
  connectivity returns.

### Operator dashboard

- Displays connectivity, gateway polling status, active SIM, and last poll time.
- Shows total users, listings, and active sessions.
- Lists active marketplace sessions.
- Provides inbound SMS, outbound queue, and market-listing views.
- Supports retrying failed queue items and deleting message records.
- Provides app logs and admin access.

### Admin CMS

Admin sessions can be enabled from **Settings** and reveal an **Admin** tab.
The admin dashboard manages:

- Units
- Districts
- Subcounties
- Parishes
- Platform settings
- Marketplace listings: hide/restore visibility or permanently delete
- Report review, blocking/unblocking, listing removal, and account deletion

The CMS uses shared-preference admin-session state in the app. The database
also stores admin credentials and role fields for the existing CMS login flow.

## Main Navigation

The app has five bottom-navigation destinations:

1. **Dashboard** - gateway status and marketplace metrics
2. **Queue** - inbound SMS, outbound SMS, and market listings
3. **Logs** - in-app success, information, and error events
4. **Settings** - admin login/logout
5. **Admin** - units, locations, and settings; visible after admin login

## SMS Entry and Commands

The only supported marketplace keywords are `BFL` and `BUYFROMLANGO`.
Send either keyword by itself to open the menu, or use it before a supported
shortcut:

- `BFL`
- `BUYFROMLANGO`
- `BFL REGISTER FULL NAME 1234`
- `BUYFROMLANGO REGISTER FULL NAME 1234`

For example, `BFL REGISTER ATIM ANNA 1234` registers the sender's phone number
under the name **ATIM ANNA** with PIN **1234**. Registration stores the PIN as a
hash and defaults district, subcounty, and parish/ward to **Lango**. The
registration shortcut is for new accounts and rejects a phone number that is
already registered. The PIN is redacted from the app's inbound-SMS log and
saved SMS record. Any four numerical digits are allowed, including PINs with
leading zeros such as `0000`, `0123`, or `9999`.

Existing SMS sessions continue through their saved menu and conversation
context. Unknown senders who send other text receive a welcome prompt telling
them to reply `BFL`.

### Shortcut commands

Use `BFL` or `BUYFROMLANGO` before each shortcut. Pipe-separated fields are
preferred in compound commands; if no pipes are used, commas are also accepted
as field separators. If required information is
missing, the gateway opens the corresponding interactive flow. Continue a
numbered menu with either a bare reply such as `2` or a prefixed reply such as
`BFL SELECT 2`.

| Action | Command | Behavior |
| --- | --- | --- |
| Register | `BFL REGISTER FULL NAME 1234` | Registers the sender with a PIN; location defaults to Lango |
| Search/buy | `BFL BUY ITEM` | Searches listings and shows matches |
| Buy | <code>BFL BUY ITEM &#124; QUANTITY</code> | Places an order when one listing matches; if several match, select one with `BFL SELECT NUMBER` |
| Request seller contact | `BFL CONTACT ITEM` | Shares a visible number or sends an approval request; select a match if needed |
| Negotiate | <code>BFL OFFER ITEM &#124; PRICE</code> | Sends an offer when one listing matches; select a match if needed |
| Start selling | `BFL SELL` | Opens the interactive listing flow |
| Create listing | `BFL SELL NAME QTY UNIT PRICE LOCATION PIN` | Creates a listing using the matching Lango location after PIN verification |
| Create listing (alias) | `BFL ADD NAME QTY UNIT PRICE LOCATION PIN` | Same as `SELL` |
| Cooperatives | `BFL COOP LIST` | Lists available cooperatives |
| Register cooperative | `BFL COOP REGISTER NAME` | Starts the interactive cooperative registration flow |
| Register cooperative directly | <code>BFL COOP REGISTER NAME &#124; DISTRICT &#124; SUBCOUNTY &#124; PARISH &#124; DESCRIPTION &#124; PHONE</code> | Registers with location in one SMS; description and phone are optional |
| Browse demands | `BFL DEMAND LIST` | Lists active bulk demands |
| Post demand | <code>BFL DEMAND POST ITEM &#124; QTY &#124; UNIT &#124; PRICE &#124; DISTRICT</code> | Posts directly; district is optional and defaults to the user's district |
| Account menu | `BFL ACCOUNT` | Opens account options |
| My listings | `BFL LISTINGS` or `BFL ACCOUNT LISTINGS` | Shows the sender's listings |
| List own items | `BFL ITEM LIST` or `BFL ITEMS` | Lists own items; use the displayed number with item commands |
| Read own item | `BFL ITEM GET NUMBER` | Shows item details; full UUIDs are also accepted |
| Add item | <code>BFL ITEM ADD NAME &#124; QTY &#124; UNIT &#124; PRICE &#124; DISTRICT &#124; SUBCOUNTY &#124; PARISH &#124; CATEGORY &#124; BYPRODUCTS &#124; SHOW_PHONE &#124; PRICE_SOURCE &#124; DESCRIPTION &#124; PIN</code> | Creates an item after PIN verification; category must already exist |
| Update own item | <code>BFL ITEM UPDATE NUMBER &#124; FIELD &#124; VALUE &#124; PIN</code> | Updates only the sender's item; supported fields: NAME, QTY, UNIT, PRICE, LOCATION, CATEGORY, BYPRODUCTS, SHOW_PHONE, STATUS, PRICE_SOURCE, DESCRIPTION |
| Delete own item | <code>BFL ITEM DELETE NUMBER &#124; PIN</code> | Permanently deletes only the sender's item and related orders |
| Report listing | <code>BFL REPORT ITEM UUID &#124; REASON</code> | Submits an item report; get the UUID from item details |
| Report account | <code>BFL REPORT ACCOUNT PHONE &#124; REASON</code> | Submits an account report; phone may be written as `07...` or `+256...` |
| Delete account | `BFL ACCOUNT DELETE` | Prompts for the account PIN |
| Delete account directly | `BFL ACCOUNT DELETE 1234` | Verifies the PIN and deletes the account immediately |
| Reset PIN | `BFL ACCOUNT PIN RESET` | Prompts for current and new PINs; reply as `CURRENT,NEW` or `CURRENT|NEW` |
| Reset PIN directly | `BFL ACCOUNT PIN RESET 1234,5678` | Verifies the old PIN and replaces it with the new PIN |
| Disable marketplace listing | Admin Dashboard → Listings → visibility icon | Hides or restores the listing without deleting it |
| Delete marketplace listing | Admin Dashboard → Listings → delete icon | Permanently deletes the listing and its related orders |
| Continue a menu | `BFL SELECT NUMBER` | Applies a selection to the current numbered menu |
| Go back | `BFL BACK` | Returns to the previous/main menu |
| Help | `BFL HELP` | Shows common shortcuts |

`BUYFROMLANGO` can replace `BFL` in every command. `SGW` is not a supported
keyword. Item updates, item deletion, direct listing creation, and account
deletion require the sender's valid 4-digit PIN. Item reads and mutations are
restricted to the sender's own listings. PINs are redacted from inbound SMS
logs. Admins can review reports in the Moderation tab, block or unblock a
reported target, dismiss reports, and permanently remove listings or accounts.
Blocked accounts cannot use SMS commands, and their listings are hidden from
marketplace search. PIN reset prompts collect the old and new PINs together so
the current PIN is not stored in the SMS session.

## Supabase Schema

Migrations in `supabase/migrations/` create and evolve the database.

| Migration | Purpose |
| --- | --- |
| `001_init.sql` | Initial products, SMS tables, search, and outbound queue |
| `002_agrimarket_reset.sql` | Destructive marketplace reset and core users, sessions, listings, and orders |
| `003_guest_pin_auth.sql` | Guest-session cleanup and PIN hashing/authentication functions |
| `004_lango_marketplace.sql` | Lango locations, categories, PIN registration, and marketplace fields |
| `005_buy_lango_privacy_negotiation_shopfront.sql` | Seller number privacy, negotiations, contact requests, and order states |
| `006_admin_rbac.sql` | Units, locations, settings, and platform configuration tables |
| `007_admin_cms_dual_roles_categories_coops_demands.sql` | CMS credentials, dual-role users, categories, cooperatives, and bulk demands |
| `008_lango_locations_seed.sql` | Seed districts, subcounties, and representative wards/parishes |
| `009_optional_location_registration.sql` | Allows registration with no location while requiring all location fields when any are supplied |
| `010_default_lango_registration_location.sql` | Defaults omitted registration location fields to `Lango` |
| `011_marketplace_moderation.sql` | Adds report intake, moderation status fields, and the Realtime publication entry |
| `012_reset_market_pin.sql` | Adds secure PIN verification and replacement for registered accounts |
| `013_settings_realtime.sql` | Enables Realtime updates for Admin platform settings |

Important tables and functions include:

- `users` - phone, name, role, PIN, location, and optional CMS credentials
- `sessions` - active SMS menu and JSON conversation context
- `products` - category, quantity, unit, price, location, seller, and privacy
- `orders` - purchase, contact, and negotiation requests
- `incoming_sms` - received SMS records
- `outbound_sms` - pending, processing, sent, or failed reply queue
- `listing_categories` - dynamic marketplace categories
- `cooperatives` - cooperative profiles and locations
- `bulk_demands` - buyer bulk-demand posts
- `moderation_reports` - item/account reports and admin review actions
- `units`, `lango_districts`, `lango_subcounties`, `lango_parishes`, `settings`
- `claim_outbound_sms` - atomically claims queue batches for processing
- `register_lango_user`, `hash_market_pin`, and `verify_market_pin` - PIN
  registration and verification
- `reset_market_pin` - verifies the current PIN and replaces it with a new
  4-digit PIN

## Prerequisites

- Windows, macOS, or Linux development machine
- Flutter stable SDK compatible with Dart `^3.9.2`
- Android SDK and an Android device/emulator
- A Supabase project
- Android SMS permissions and a physical SIM-capable device for real sending
- Supabase migrations executed in numeric order

For reliable device operation, SMS sending usually requires a physical Android
device and Android SMS permissions. Emulator support is limited.

## Supabase Setup

Create a Supabase project, open its SQL editor or migration tooling, and apply
the migrations in this order:

```text
001_init.sql
002_agrimarket_reset.sql
003_guest_pin_auth.sql
004_lango_marketplace.sql
005_buy_lango_privacy_negotiation_shopfront.sql
006_admin_rbac.sql
007_admin_cms_dual_roles_categories_coops_demands.sql
008_lango_locations_seed.sql
009_optional_location_registration.sql
010_default_lango_registration_location.sql
011_marketplace_moderation.sql
012_reset_market_pin.sql
013_settings_realtime.sql
```

Use Supabase CLI migration deployment if Supabase CLI is configured, or apply
the files manually in a clean database.

> Migration `002_agrimarket_reset.sql` is destructive: it drops existing
> gateway and marketplace tables. Do not apply it to a database that contains
> data you need to preserve.

## App Configuration

Create `.env` in the repository root:

```dotenv
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_SERVICE_ROLE_KEY=your-service-role-key
```

Or pass the values as Dart defines:

```powershell
flutter run `
  --dart-define=SUPABASE_URL=https://your-project.supabase.co `
  --dart-define=SUPABASE_SERVICE_ROLE_KEY=your-service-role-key
```

The app loads Dart defines first and falls back to `.env`.

### Credential and security warning

This app currently initializes Supabase with a service-role key supplied to the
Flutter client. A service-role key bypasses Row Level Security and must be
treated as an application secret.

- Do not commit real `.env` credentials.
- Do not distribute a public APK containing the service-role key.
- Keep service-role builds limited to controlled operator devices.
- A production design should replace direct service-role access with restricted
  server-side APIs or authenticated RLS policies.

## Install and Run

Install dependencies:

```powershell
flutter pub get
```

Run on an Android device:

```powershell
flutter run
```

Run with explicit Supabase configuration:

```powershell
flutter run `
  --dart-define=SUPABASE_URL=https://your-project.supabase.co `
  --dart-define=SUPABASE_SERVICE_ROLE_KEY=your-service-role-key
```

On first launch, grant or accept the Android prompts for SMS, phone, notification,
and background/battery permissions. On many OEM devices, allow the app to run
without battery optimization for reliable boot and polling behavior.

## Build an APK

Build a universal release APK locally:

```powershell
flutter build apk --release
```

To supply Supabase configuration during the build:

```powershell
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://your-project.supabase.co `
  --dart-define=SUPABASE_SERVICE_ROLE_KEY=your-service-role-key
```

The APK is written under:

```text
build/app/outputs/flutter-apk/
```

## GitHub Actions Build

The workflow in `.github/workflows/build.yml` builds a universal release APK on
pushes to `main` or manually from the Actions tab.

Configure these repository Actions secrets:

| Secret | Required | Purpose |
| --- | --- | --- |
| `SUPABASE_URL` | Yes | Supabase project URL |
| `SUPABASE_SERVICE_ROLE_KEY` | Yes | Supabase service-role key |
| `KEYSTORE_BASE64` | Optional | Base64-encoded release keystore |
| `KEYSTORE_PASSWORD` | Optional | Release keystore password |
| `KEY_ALIAS` | Optional | Release key alias |
| `KEY_PASSWORD` | Optional | Release key password |

If signing secrets are not configured, the workflow builds a less-portable
debug-signed release artifact and should not be used for public distribution.

## Tests

Run all Flutter tests:

```powershell
flutter test
```

The test suite includes coverage for:

- SMS start-word recognition
- One-line `BFL` power commands
- Legacy `SGW` command parsing
- USSD-style parser error cases

## Project Structure

```text
lib/
  main.dart                   App shell and bottom navigation
  supabase_client.dart        Supabase initialization
  screens/
    home_screen.dart          Gateway dashboard
    messages_screen.dart      SMS and marketplace views
    log_screen.dart           In-app logs
    settings_screen.dart      Settings and admin access
    admin_login_screen.dart   Admin credential login
    admin_screen.dart         Units, locations, and settings CMS
  services/
    auth_service.dart         Admin session and PIN helpers
    polling_service.dart      Outbound SMS queue polling
    sms_receiver_service.dart Incoming SMS handling
    sim_service.dart          Dual-SIM discovery
    ussd_engine.dart          BFL menu and marketplace flow
  utils/
    app_logger.dart           In-app logging
    command_parser.dart       BFL/BUYFROMLANGO command parser utility
    sms_formatter.dart        SMS length formatting
supabase/migrations/          Supabase SQL migrations
test/                         Flutter unit tests
android/                     Android project and release configuration
.github/workflows/build.yml   APK build workflow
```

## Default Gateway Number

The app defaults the stored `gateway_phone` preference to `+256773896818` on
first launch. The value can be updated in SharedPreferences as
`gateway_phone`; SMS routing should use the actual phone number assigned to the
gateway device.
"# buyfromlango-gateway-app" 
