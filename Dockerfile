# cloudron/base 5.1.0 (Ubuntu 24.04) no longer ships PHP. 5.0.0 bundled PHP 8.3, vulnerable to the
# unauthenticated RCEs CVE-2026-109618 / CVE-2026-109619 (CERT-EU 2026-018); Odoo does not need PHP.
FROM cloudron/base:5.1.0@sha256:1c0666c9abe9e2090d33686826d4e97769b799124573118d41e0d7485135748e
# Reference: https://github.com/odoo/docker/blob/master/20.0/Dockerfile
#
# Odoo 20.1 is published as the 'saas-20.1' branch only: there is no nightly .deb for it. The 20.0
# nightly .deb installs the (identical) system dependencies and the service layout, then its Python
# code is replaced with the pinned saas-20.1 source.

SHELL ["/bin/bash", "-xo", "pipefail", "-c"]

RUN mkdir -p /app/code /app/pkg /app/data
WORKDIR /app/code

# Fail the build if a PHP interpreter ever comes back into the image (nothing here needs one)
RUN if command -v php >/dev/null || dpkg -l 'php*' 2>/dev/null | grep -q '^ii'; then \
        echo "PHP must not be part of this image" >&2; exit 1; \
    fi

# The .debs and the source are fetched on the host into vendor/ (see dev-scripts/fetch-debs.sh) because
# the build network intercepts TLS; their checksums are still checked against upstream values.
#   https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6.1-3/wkhtmltox_0.12.6.1-3.jammy_amd64.deb
#   https://nightly.odoo.com/20.0/nightly/deb/odoo_20.0.20261231_all.deb
#   https://github.com/odoo/odoo/archive/${ODOO_COMMIT}.tar.gz  (branch saas-20.1)
#   https://github.com/odoo/design-themes/archive/${THEMES_COMMIT}.tar.gz  (website themes, branch saas-20.1)
ARG ODOO_VERSION=saas-20.1
ARG ODOO_COMMIT=d08735da858dfe7a2415e6d4be6f9fe192ee76cf
ARG THEMES_COMMIT=11e7eb69879d3431f1164f6528299bb2c6dbd8a6
COPY vendor/wkhtmltox.deb vendor/odoo.deb vendor/odoo-src.tar.gz vendor/odoo-themes.tar.gz /tmp/

# The base image ships the Redis apt repository without its current signing key, which makes
# 'apt-get update' fail. Nothing is installed from it, so drop the source.
RUN grep -rl 'packages.redis.io' /etc/apt/sources.list.d/ | xargs -r rm -f

# wkhtmltopdf (patched Qt build used by the official Odoo image)
RUN echo '967390a759707337b46d1c02452e2bb6b2dc6d59 /tmp/wkhtmltox.deb' | sha1sum -c - && \
    echo 'e548cc513e459921ec7a337c2d461446a995e06e /tmp/odoo.deb' | sha1sum -c - && \
    echo '65bb89814707637eb371a7da66c90554cdceb93199b64daeed6f59a34d066727  /tmp/odoo-src.tar.gz' | sha256sum -c - && \
    echo 'f0216ee588c938f7c5f5f5f301f99c6eef13ed7cd7ed8071d5960d1c6e1b0978  /tmp/odoo-themes.tar.gz' | sha256sum -c - && \
    apt-get update && \
    apt-get install -y --no-install-recommends /tmp/wkhtmltox.deb fonts-noto-cjk node-less python3-ldap && \
    printf 'path-exclude=/usr/lib/python3/dist-packages/addons/*\n' > /etc/dpkg/dpkg.cfg.d/odoo-code-from-source && \
    apt-get install -y --no-install-recommends /tmp/odoo.deb && \
    test ! -e /usr/lib/python3/dist-packages/addons/account && \
    rm -rf /var/lib/apt/lists/* /tmp/*.deb

# Replace the 20.0 code from the .deb with the saas-20.1 source (same layout: all addons in odoo/addons).
# The .deb also ships the website themes, which live in their own repository.
RUN d=/usr/lib/python3/dist-packages/odoo && \
    mkdir /tmp/src && tar -xzf /tmp/odoo-src.tar.gz -C /tmp/src --strip-components=1 && \
    rm -rf "$d" && mv /tmp/src/odoo "$d" && cp -a /tmp/src/addons/. "$d/addons/" && \
    install -m 0755 /tmp/src/setup/odoo /usr/bin/odoo && \
    rm -rf /tmp/src /tmp/odoo-src.tar.gz && \
    mkdir /tmp/themes && tar -xzf /tmp/odoo-themes.tar.gz -C /tmp/themes --strip-components=1 && \
    for m in /tmp/themes/*/__manifest__.py; do cp -a "$(dirname "$m")" "$d/addons/"; done && \
    rm -rf /tmp/themes /tmp/odoo-themes.tar.gz && \
    test -d "$d/addons/theme_clean" && \
    python3 -m compileall -q -j 0 "$d" >/dev/null && \
    grep -q "version_info = ('saas~20', 1," "$d/release.py" && \
    test -d "$d/addons/base" && test -d "$d/addons/web" && \
    echo "${ODOO_VERSION}.${ODOO_COMMIT:0:12}" > /app/pkg/ODOO_RELEASE

# Map Cloudron's 'displayname' LDAP attribute to the Odoo user name instead of 'cn'
RUN f=/usr/lib/python3/dist-packages/odoo/addons/auth_ldap/models/res_company_ldap.py && \
    if grep -q "ldap_entry\[1\]\['cn'\]" "$f"; then \
        sed -i "s/ldap_entry\[1\]\['cn'\]/(ldap_entry[1].get('displayname') or ldap_entry[1]['cn'])/" "$f"; \
    fi

RUN rm -rf /var/log/nginx && mkdir -p /run/nginx && ln -s /run/nginx /var/log/nginx

COPY start.sh configure.py migrate-modules.sql odoo.conf.sample nginx.conf /app/pkg/
RUN chmod +x /app/pkg/start.sh

CMD [ "/app/pkg/start.sh" ]
