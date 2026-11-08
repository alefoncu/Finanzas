# Finanzas (macOS)

Native personal-finance app for **macOS 26+** — SwiftUI, SwiftData, Swift Charts, CryptoKit. No backend,
no login. Financial records stay on the Mac. Optional daily market prices request public symbols from Yahoo Finance.

## Build & run

```bash
brew install xcodegen          # once
./build.sh                     # generates Finanzas.xcodeproj and builds
open Finanzas.xcodeproj        # or run from Xcode (scheme "Finanzas")
```

**Install in /Applications** (do this after every change so the installed app stays up to date):

```bash
./install.sh
```

Logic tests (parsers, import, analytics, transfers…) run natively without Xcode UI:

```bash
swift test --scratch-path /tmp/finlogic-build
```

> Tip: keep the build output outside iCloud-synced folders (`build.sh` already uses `/tmp`).

**Reviewing the UI without touching real data** (Debug builds only): launch the built app with `-seedDemo` (throw-away in-memory
store with sample data), `-appearance light|dark`, and `-importDemoFile <csv>` to open the import wizard on a file without the
system file picker, and `-demoDraftCurrency USD` to open the new-movement form in a foreign currency.

## Layout

| Folder | Content |
|---|---|
| `Finanzas/Models` | SwiftData models + import value types (`ImportedTransaction`, `SpreadsheetTable`, `StatementColumnMapping`) |
| `Finanzas/Services/Analytics` | Finance, loan, investment, net-worth, safe-to-spend, insights, recurring detection |
| `Finanzas/Services/Import` | CSV / XLSX parsing, header + column detection, normalizer, categorizer, duplicates, transfers between own accounts |
| `Finanzas/Services/Investments` | `MarketDataService` protocol, manual prices, optional daily closing prices, position ledger |
| `Finanzas/Views`, `Components`, `Theme` | SwiftUI (no business logic) |
| `FinanzasTests` | Swift Testing suites (shared by the Xcode target and `swift test`) |

`Package.swift` only compiles the UI-free folders so the tests can run on macOS without a simulator.

## Rules the app enforces

* Investments are never mixed with spendable cash.
* Bank statements are processed locally, never uploaded, never stored; nothing is imported without a preview.
* Duplicates are detected (SHA-256 fingerprint) and never silently imported.
* The original bank description is always kept.
* **Transfers between your own accounts (BBVA ↔ Revolut) are detected and counted as neither income nor expense**
  (bank keywords, account-holder name, Revolut top-ups / exchanges / pockets, and opposite-amount pairing across banks).
* Forecasts are phrased as estimates; the app is not a broker and gives no advice.

## Safety & data

* **Backups**: JSON copies (weekly by default, rotating) in a folder you can choose; restore = merge or replace, always preceded by a safety copy.
  The store itself is snapshotted before any data-layout change (`StoreSnapshot`). `FINANZAS_OLD_STORE=<path> swift test --filter realInstalledStoreMigrates` checks that an old database still opens.
* **Lock**: optional Touch ID / password (`AppLockController`). **Diagnostic log**: local and redacted (`ErrorLog`).
* Transactions: search runs over the whole history (text or amount); "Select" edits several movements at once (category, tags, delete).
* Summary: this month so far against the same stretch of the previous month; budgets can carry unspent money over and warn at 80 %.
* Also: savings goals, subscriptions view, local notifications (no amounts), advanced categorisation rules, tags and split movements,
  foreign-currency movements with manual rates, PDF reports, welcome guide.
* **Touch Bar** on supported Macs uses native AppKit controls. Tap or hold the section icon to navigate. Movements expose month navigation
  (tap the month to return to the current one), type filters and selection; fixed expenses, loans, investments and planning have their own controls.
  Entry/edit sheets expose native Cancel/Save actions with validation; movement forms also offer income/expense and a scrollable category picker.
  Import follows the wizard's current step, and PDF export has period controls. **View → Customize Touch Bar** can add/reorder search, import,
  report and lock actions. Typing suggestions retain their system slot. While locked, only Unlock is available; each window owns its own bar.

Native Touch Bar checks (synthetic AppKit controls; no hardware or personal data required):

```bash
./scripts/test-touchbar.sh
```

## Planning

The **Planning** sidebar section opens on **Goals and savings**, combining goal management and savings planning in one screen. Goals no longer have a separate sidebar entry. Shortcuts from the dashboard, fixed expenses, loans and investments open the relevant planning area.

* **Spending opportunities**: evidence from the last 30 days, editable reduction targets, dismiss/postpone actions and a 30-day follow-up. Charges are review signals, not proof of waste.
* **Debt plans**: compare snowball, avalanche and a small-debt-first hybrid with the same monthly budget, freed-payment rollover, a fee assumption, monthly schedules and a balance chart. Confirm fixed rates/payments and no new borrowing before calculating; dates start next month.
* **Goals and savings** (the first area): create goals, track progress, edit deadlines and record contributions, followed by emergency-fund coverage, optional link to a goal, three contribution scenarios, ordered allocation across goals and optional local reminders. Applying its monthly target replaces the existing target. Current-month goal allocations and the target share one reserve; they are never added twice. No real transfer is executed.
* **Income**: confirm payer groups and review concentration over six completed budget months, excluding refunds and own-account transfers. Missing receipts can reflect incomplete statements. Expand **Income growth** for three editable salary-negotiation scripts and rehearsal notes, plus side-project assumptions, manual assessment matrix, costs/revenue/hours and a 30-day experiment checklist. No market evidence or client demand is invented.

**Financial independence**, accessible from Planning, Savings plan and Investments, adds the video's salary ×300, 50/30/20 and three-salary reserve examples as editable scenarios. It compares percentage limits with recorded spending, projects invested capital using explicit return, fees, inflation and emergency-first assumptions, and compares starting contributions now with starting five years later. A separate calculator models manual bank interest and cashback assumptions, including TAE/TIN, caps, duration, tax and fees. It never assumes that a promoted bank offer remains current. The withdrawal-rate assumption is distinct from investment returns, and emergency savings never count as invested capital.

Planning documents stay in SwiftData and are included in version-5 JSON backups. Versions 1–4 remain readable; merge preserves existing plans, and replace restores the backup's plans. Unknown or malformed planning payloads are rejected before a restore changes the store.

## Localization

Keys are the English text (`loc("Safe to spend")`); Spanish lives in `Resources/es.lproj/Localizable.strings`.
`python3 extract_keys.py --missing` lists untranslated keys.

Daily prices: configure the exact Yahoo Finance symbol in each confirmed open position. Currency must match; no automatic metal/product mapping is assumed. Completed UTC days are used, so today's close becomes available the next day. Refresh runs hourly while open and on activation; the app does not run while closed. Network failures preserve existing values. Provider availability is not guaranteed. Symbol settings are local preferences, separate from data backups.
