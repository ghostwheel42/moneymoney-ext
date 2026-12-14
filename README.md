# MoneyMoney extensions

This repository contains some extensions for [MoneyMoney](https://moneymoney-app.com/).

## JSON export & import

`json-export.lua` and `json-import.lua` allow to export and import transactions to/from JSON.

### Installation

- Locate your database folder by clicking on `Show Database in Finder` in the `Help` menu
- Copy `json-export.lua` and `json-import.lua` in the `Extensions` folder

### Export

- Filter or mark the transactions to be exported
- Select `Account`/`Export Transactions...`
- Choose the `JSON` format, enter a filename and press `Export`

### Import

- Select the account you want to import into
- Select `Account`/`Import Transactions...`
- Choose the `JSON` format, select the file you want to import and press `Import`

## Development

Needs [Task](https://taskfile.dev), Lua, StyLua and selene.

- `task format`: format with StyLua
- `task lint`: `stylua --check` and `selene` (configs `stylua.toml`, `selene.toml`, MoneyMoney API definition `moneymoney.yml`)
- `task test`: round-trip test `tests/roundtrip.lua` in three time zones
- `task ci`: the GitHub Actions job (`tools/ci.sh`) locally in its container image, run as linux/amd64 since selene has no arm64 Linux build
