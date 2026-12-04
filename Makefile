.PHONY: frontend backend build package test clean

VERSION ?= dev
DIST_DIR := dist

frontend:
	cd frontend && npm ci && npm run build
	rm -rf backend/web/dist
	mkdir -p backend/web/dist
	cp -R frontend/dist/. backend/web/dist/

backend:
	cd backend && go build -o ../bin/wireguard-ui .

build: frontend backend

package: frontend
	@mkdir -p $(DIST_DIR)
	@for arch in amd64 arm64; do \
		pkg="wireguard-ui-$(VERSION)-linux-$${arch}"; \
		stage="$(DIST_DIR)/$${pkg}"; \
		rm -rf "$${stage}"; \
		mkdir -p "$${stage}"; \
		(cd backend && CGO_ENABLED=0 GOOS=linux GOARCH="$${arch}" go build -ldflags="-w -s" -o "../$${stage}/wireguard-ui" .); \
		cp deploy/install.sh deploy/uninstall.sh deploy/wireguard-ui.service deploy/env.example "$${stage}/"; \
		chmod +x "$${stage}/wireguard-ui" "$${stage}/install.sh" "$${stage}/uninstall.sh"; \
		tar -C "$(DIST_DIR)" -czf "$(DIST_DIR)/$${pkg}.tar.gz" "$${pkg}"; \
		rm -rf "$${stage}"; \
	done
	@echo "Built packages in $(DIST_DIR)/"

test:
	cd backend && go test ./...

clean:
	rm -rf bin $(DIST_DIR) frontend/dist backend/web/dist
	mkdir -p backend/web/dist
	@echo "restore placeholder with: git checkout -- backend/web/dist/index.html"
