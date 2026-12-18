IMAGE ?= vpc-foundation-app:dev

.PHONY: docker-build docker-run test fmt validate

docker-build:
	docker build -t $(IMAGE) app

docker-run:
	docker run --rm -p 8080:8080 --read-only --cap-drop ALL $(IMAGE)

test:
	python -m pytest -q

fmt:
	terraform fmt -recursive terraform

validate:
	for d in terraform/bootstrap terraform/envs/dev; do (cd $$d && terraform init -backend=false -input=false >/dev/null && terraform validate); done
