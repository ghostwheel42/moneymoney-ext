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

Format with `stylua .` and lint with `selene .`; configs are `stylua.toml`, `selene.toml` and the MoneyMoney API definition `moneymoney.yml`.
