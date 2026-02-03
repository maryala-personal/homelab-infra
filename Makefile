.PHONY: setup start stop status deploy-infra tunnel-info teardown

setup:
	./scripts/setup-minikube.sh

start:
	minikube start

stop:
	minikube stop

status:
	@echo "=== Cluster Status ==="
	minikube status
	@echo ""
	@echo "=== Namespaces ==="
	kubectl get namespaces
	@echo ""
	@echo "=== All Pods ==="
	kubectl get pods -A
	@echo ""
	@echo "=== Ingresses ==="
	kubectl get ingress -A

deploy-infra:
	kubectl apply -k k8s/infrastructure/

tunnel-info:
	./scripts/setup-tailscale.sh

teardown:
	./scripts/teardown.sh
