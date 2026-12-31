#!/bin/bash
# Download the .debs and the Odoo source used by the Dockerfile into vendor/ (checksums are checked at build time)
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p vendor
curl -fsSL -o vendor/wkhtmltox.deb https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6.1-3/wkhtmltox_0.12.6.1-3.jammy_amd64.deb
curl -fsSL -o vendor/odoo.deb https://nightly.odoo.com/20.0/nightly/deb/odoo_20.0.20261231_all.deb
curl -fsSL -o vendor/odoo-src.tar.gz https://github.com/odoo/odoo/archive/d08735da858dfe7a2415e6d4be6f9fe192ee76cf.tar.gz
curl -fsSL -o vendor/odoo-themes.tar.gz https://github.com/odoo/design-themes/archive/11e7eb69879d3431f1164f6528299bb2c6dbd8a6.tar.gz
