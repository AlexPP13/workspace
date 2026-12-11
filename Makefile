.PHONY: down gateway-alias init kube play resources sync validate workspace tls certificate mkcert

include .env.skel

export NAMESPACE := workspace
export IMAGE_PULL_POLICY := IfNotPresent

down gateway-alias init kube play resources sync validate workspace:
	$(MAKE) -f Makefile.skel $@

# Generate a local development TLS certificate for localhost subdomains
tls:
	@if test -s ./infrastructure/secrets/gateway/tls.crt && test -s ./infrastructure/secrets/gateway/tls.key; then :; \
	elif test ! -e ./infrastructure/secrets/gateway/tls.crt && test ! -e ./infrastructure/secrets/gateway/tls.key; then $(MAKE) certificate; \
	else printf '%s\n' 'Incomplete gateway TLS pair; restore both tls.crt and tls.key before starting.' >&2; exit 1; fi

certificate:
	@mkdir -p ./infrastructure/secrets/gateway
	@umask 077; podman run --rm \
	-v ./infrastructure/secrets/gateway:/certs:Z \
	docker.io/alpine/openssl:latest req -x509 -noenc -sha256 -days 365 -newkey rsa:2048 -keyout /certs/tls.key -out /certs/tls.crt -subj "/C=US/ST=workspace/L=workspace/O=workspace/CN=localhost" -addext "subjectAltName=DNS:localhost,DNS:*.localhost,DNS:*.workspace.localhost,DNS:*.appfusion.localhost,DNS:alexbrasser.com,DNS:*.alexbrasser.com,DNS:*.workspace.alexbrasser.com,DNS:*.appfusion.alexbrasser.com"

# Generate a locally trusted TLS certificate and trust its CA in Ungoogled Chromium.
# Restart Chromium after running this target to load the updated NSS database.
mkcert:
	@podman run --rm --userns=keep-id --security-opt label=disable \
		-v ./infrastructure/secrets/gateway:/certs \
		-v "$$HOME/.local/share:/mkcert-data" \
		-v "$$HOME/.var/app/io.github.ungoogled_software.ungoogled_chromium:/chromium-data" \
		-e CAROOT=/mkcert-data/mkcert \
		--entrypoint sh docker.io/alpine/mkcert:latest -ec '\
			mkdir -p /mkcert-data/mkcert /chromium-data/data/pki/nssdb; \
			mkcert -cert-file /certs/tls.crt -key-file /certs/tls.key localhost "*.localhost" "*.workspace.localhost" "*.appfusion.localhost" alexbrasser.com "*.alexbrasser.com" "*.workspace.alexbrasser.com" "*.appfusion.alexbrasser.com"; \
			if [ ! -f /chromium-data/data/pki/nssdb/cert9.db ]; then certutil -d sql:/chromium-data/data/pki/nssdb -N --empty-password; fi; \
			certutil -d sql:/chromium-data/data/pki/nssdb -D -n "mkcert local development CA" 2>/dev/null || true; \
			certutil -d sql:/chromium-data/data/pki/nssdb -A -n "mkcert local development CA" -t "C,," -i /mkcert-data/mkcert/rootCA.pem'
