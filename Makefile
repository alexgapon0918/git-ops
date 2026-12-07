# ECS operations for goodloan-staging
# Usage: make backend-migrate, make backend-shell CMD="collectstatic --noinput", etc.

AWS_PROFILE    := gdln-wr
REGION         := us-east-1
CLUSTER        := goodloan-staging-ecs-cluster
SERVICE        := goodloan-staging-backend
TASK_DEF       := goodloan-staging-backend
CONTAINER      := backend
SUBNETS        := subnet-09ba0adbaae16853f,subnet-09a89d815f50ff403
SG             := sg-0549389809d4adc97
ECR_REPO       := 281759638442.dkr.ecr.us-east-1.amazonaws.com/goodloan-backend
ECR_CALC_REPO  := 281759638442.dkr.ecr.us-east-1.amazonaws.com/goodloan-calculations
CALC_SERVICE   := goodloan-staging-calculations
LOG_GROUP      := /aws/ecs/goodloan-staging
BACKEND_DIR    := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))../backend
CALC_DIR       := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))../calculations

AWS            := AWS_PROFILE=$(AWS_PROFILE) aws --region $(REGION)
NETWORK_CFG    := awsvpcConfiguration={subnets=[$(SUBNETS)],securityGroups=[$(SG)],assignPublicIp=DISABLED}

# --- Run tasks ---

.PHONY: backend-migrate
backend-migrate: ## Run Django migrations on for_auth database
	$(AWS) ecs run-task \
		--cluster $(CLUSTER) \
		--task-definition $(TASK_DEF) \
		--launch-type FARGATE \
		--network-configuration '$(NETWORK_CFG)' \
		--overrides '{"containerOverrides":[{"name":"$(CONTAINER)","command":["python","manage.py","migrate","--database","for_auth"]}]}' \
		--query 'tasks[0].taskArn' --output text

.PHONY: backend-migrate-sales
backend-migrate-sales: ## Run Django migrations on sales (default) database
	$(AWS) ecs run-task \
		--cluster $(CLUSTER) \
		--task-definition $(TASK_DEF) \
		--launch-type FARGATE \
		--network-configuration '$(NETWORK_CFG)' \
		--overrides '{"containerOverrides":[{"name":"$(CONTAINER)","command":["python","manage.py","migrate","--database","default"]}]}' \
		--query 'tasks[0].taskArn' --output text

.PHONY: backend-shell
backend-shell: ## Run arbitrary management command: make backend-shell CMD="collectstatic --noinput"
	$(AWS) ecs run-task \
		--cluster $(CLUSTER) \
		--task-definition $(TASK_DEF) \
		--launch-type FARGATE \
		--network-configuration '$(NETWORK_CFG)' \
		--overrides '{"containerOverrides":[{"name":"$(CONTAINER)","command":["python","manage.py",$(shell echo $(CMD) | sed "s/[^ ]*/\"&\"/g" | sed "s/ /,/g")]}]}' \
		--query 'tasks[0].taskArn' --output text

.PHONY: backend-create-user
backend-create-user: ## Create e2e_admin superuser with static OTP tokens
	$(AWS) ecs run-task \
		--cluster $(CLUSTER) \
		--task-definition $(TASK_DEF) \
		--launch-type FARGATE \
		--network-configuration '$(NETWORK_CFG)' \
		--overrides '{"containerOverrides":[{"name":"$(CONTAINER)","command":["python","manage.py","create_e2e_user"]}]}' \
		--query 'tasks[0].taskArn' --output text

.PHONY: backend-create-staging-tester
backend-create-staging-tester: ## Provision per-tester sales-team account. Args: USERNAME=<name> EMAIL=<addr> [FORCE=1]
	@test -n "$(USERNAME)" || { echo "USERNAME=<name> required"; exit 1; }
	@test -n "$(EMAIL)" || { echo "EMAIL=<addr> required"; exit 1; }
	@command -v jq >/dev/null || { echo "jq not found — install with 'brew install jq'"; exit 1; }
	@_OVERRIDE=$$(jq -nc \
	    --arg u "$(USERNAME)" \
	    --arg e "$(EMAIL)" \
	    --argjson force $(if $(FORCE),true,false) \
	    '{containerOverrides:[{name:"$(CONTAINER)",command:(["python","manage.py","create_staging_tester","--username",$$u,"--email",$$e] + (if $$force then ["--force"] else [] end))}]}') && \
	$(AWS) ecs run-task \
		--cluster $(CLUSTER) \
		--task-definition $(TASK_DEF) \
		--launch-type FARGATE \
		--network-configuration '$(NETWORK_CFG)' \
		--overrides "$$_OVERRIDE" \
		--query 'tasks[0].taskArn' --output text

.PHONY: seed-staging
seed-staging: ## Seed staging DB with sample users and financial data
	$(AWS) ecs run-task \
		--cluster $(CLUSTER) \
		--task-definition $(TASK_DEF) \
		--launch-type FARGATE \
		--network-configuration '$(NETWORK_CFG)' \
		--overrides '{"containerOverrides":[{"name":"$(CONTAINER)","command":["python","manage.py","seed_staging_data"]}]}' \
		--query 'tasks[0].taskArn' --output text

# --- Build & deploy ---

.PHONY: backend-build
backend-build: ## Build backend Docker image
	docker build --platform linux/amd64 -t $(ECR_REPO):latest $(BACKEND_DIR)

.PHONY: backend-push
backend-push: ## Push backend image to ECR
	$(AWS) ecr get-login-password | docker login --username AWS --password-stdin $(firstword $(subst /, ,$(ECR_REPO)))
	docker push $(ECR_REPO):latest

.PHONY: backend-deploy
backend-deploy: ## Force new ECS deployment
	$(AWS) ecs update-service \
		--cluster $(CLUSTER) \
		--service $(SERVICE) \
		--force-new-deployment \
		--query 'service.deployments[0].status' --output text

.PHONY: backend-build-deploy
backend-build-deploy: backend-build backend-push backend-deploy ## Build, push, and deploy

.PHONY: calc-build
calc-build: ## Build calculations Docker image
	docker build --platform linux/amd64 -t $(ECR_CALC_REPO):latest $(CALC_DIR)

.PHONY: calc-push
calc-push: ## Push calculations image to ECR
	$(AWS) ecr get-login-password | docker login --username AWS --password-stdin $(firstword $(subst /, ,$(ECR_CALC_REPO)))
	docker push $(ECR_CALC_REPO):latest

.PHONY: calc-deploy
calc-deploy: ## Force new calculations ECS deployment
	$(AWS) ecs update-service \
		--cluster $(CLUSTER) \
		--service $(CALC_SERVICE) \
		--force-new-deployment \
		--query 'service.deployments[0].status' --output text

.PHONY: svc-deploy
svc-deploy: ## Force new deployment for any service: make svc-deploy SVC=grafana
	$(AWS) ecs update-service \
		--cluster $(CLUSTER) \
		--service goodloan-staging-$(SVC) \
		--force-new-deployment \
		--query 'service.deployments[0].status' --output text

.PHONY: svc-stop-tasks
svc-stop-tasks: ## Stop all running tasks for a service: make svc-stop-tasks SVC=grafana
	@for arn in $$($(AWS) ecs list-tasks --cluster $(CLUSTER) --service-name goodloan-staging-$(SVC) --query 'taskArns[*]' --output text); do \
		echo "Stopping: $$arn"; \
		$(AWS) ecs stop-task --cluster $(CLUSTER) --task "$$arn" --reason "Manual stop for redeployment" --query 'task.lastStatus' --output text; \
	done

.PHONY: calc-build-deploy
calc-build-deploy: calc-build calc-push calc-deploy ## Build, push, and deploy calculations

# --- Secrets ---

.PHONY: vpn-creds
vpn-creds: ## Show VPN credentials
	@echo "=== VPN Password ===" && $(AWS) secretsmanager get-secret-value \
		--secret-id staging/vpn-pass --query 'SecretString' --output text && \
		echo "\n=== IPSec PSK ===" && $(AWS) secretsmanager get-secret-value \
		--secret-id staging/vpn-ipsec-secret --query 'SecretString' --output text

.PHONY: vpc-curl
vpc-curl: ## HTTP GET from VPC: make vpc-curl URL=http://grafana.staging.local:3000/api/health
	$(AWS) ecs run-task \
		--cluster $(CLUSTER) \
		--task-definition $(TASK_DEF) \
		--launch-type FARGATE \
		--network-configuration '$(NETWORK_CFG)' \
		--overrides '{"containerOverrides":[{"name":"$(CONTAINER)","command":["python","-c","import urllib.request;print(urllib.request.urlopen(\"$(URL)\").read().decode())"]}]}' \
		--query 'tasks[0].taskArn' --output text

# --- Observability ---

OPENSEARCH_EP  := opensearch.staging.local

.PHONY: opensearch-query
opensearch-query: ## Query OpenSearch from VPC: make opensearch-query PATH="_cat/indices?v"
	$(AWS) ecs run-task \
		--cluster $(CLUSTER) \
		--task-definition $(TASK_DEF) \
		--launch-type FARGATE \
		--network-configuration '$(NETWORK_CFG)' \
		--overrides '{"containerOverrides":[{"name":"$(CONTAINER)","command":["python","-c","import urllib.request,ssl;ctx=ssl._create_unverified_context();print(urllib.request.urlopen(\"https://$(OPENSEARCH_EP)/$(PATH)\",context=ctx).read().decode())"]}]}' \
		--query 'tasks[0].taskArn' --output text

.PHONY: opensearch-search
opensearch-search: ## Search OpenSearch with query DSL: make opensearch-search INDEX="traces*" BODY='{"size":5}'
	$(AWS) ecs run-task \
		--cluster $(CLUSTER) \
		--task-definition $(TASK_DEF) \
		--launch-type FARGATE \
		--network-configuration '$(NETWORK_CFG)' \
		--overrides '{"containerOverrides":[{"name":"$(CONTAINER)","command":["python","-c","import urllib.request,json,ssl\nctx=ssl._create_unverified_context()\nd=json.dumps($(BODY)).encode()\nh={\"Content-Type\":\"application/json\"}\nr=urllib.request.Request(\"https://$(OPENSEARCH_EP)/$(INDEX)/_search\",d,h,method=\"POST\")\nprint(urllib.request.urlopen(r,context=ctx).read().decode())"]}]}' \
		--query 'tasks[0].taskArn' --output text

.PHONY: opensearch-setup
opensearch-setup: ## Create OpenSearch Dashboards index patterns
	$(AWS) ecs run-task \
		--cluster $(CLUSTER) \
		--task-definition $(TASK_DEF) \
		--launch-type FARGATE \
		--network-configuration '$(NETWORK_CFG)' \
		--overrides '{"containerOverrides":[{"name":"$(CONTAINER)","command":["python","-c","import urllib.request,json,ssl\nctx=ssl._create_unverified_context()\nh={\"Content-Type\":\"application/json\",\"osd-xsrf\":\"true\"}\nep=\"https://$(OPENSEARCH_EP)/_dashboards/api/saved_objects/index-pattern/\"\ndef mk(i,t,f):\n try:\n  d=json.dumps({\"attributes\":{\"title\":t,\"timeFieldName\":f}}).encode()\n  urllib.request.urlopen(urllib.request.Request(ep+i,d,h,method=\"POST\"),context=ctx)\n  print(t+\": created\")\n except urllib.request.HTTPError as e:\n  print(t+(\": exists\" if e.code==409 else \": error \"+str(e.code)))\nmk(\"traces\",\"traces*\",\"startTime\")\nmk(\"logs\",\"logs*\",\"@timestamp\")"]}]}' \
		--query 'tasks[0].taskArn' --output text

.PHONY: opensearch-ism-setup
opensearch-ism-setup: ## Apply 30-day ISM retention policy to logs and traces indices
	$(AWS) ecs run-task \
		--cluster $(CLUSTER) \
		--task-definition $(TASK_DEF) \
		--launch-type FARGATE \
		--network-configuration '$(NETWORK_CFG)' \
		--overrides '{"containerOverrides":[{"name":"$(CONTAINER)","command":["python","-c","import urllib.request,json,ssl\nctx=ssl._create_unverified_context()\nep=\"https://$(OPENSEARCH_EP)\"\npolicy={\"policy\":{\"description\":\"Delete indices older than 30 days\",\"default_state\":\"active\",\"states\":[{\"name\":\"active\",\"actions\":[],\"transitions\":[{\"state_name\":\"delete\",\"conditions\":{\"min_index_age\":\"30d\"}}]},{\"name\":\"delete\",\"actions\":[{\"delete\":{}}],\"transitions\":[]}],\"ism_template\":[{\"index_patterns\":[\"traces*\"],\"priority\":100},{\"index_patterns\":[\"logs*\"],\"priority\":100}]}}\nd=json.dumps(policy).encode()\nh={\"Content-Type\":\"application/json\"}\nr=urllib.request.Request(ep+\"/_plugins/_ism/policies/delete-after-30d\",d,h,method=\"PUT\")\ntry:\n res=urllib.request.urlopen(r,context=ctx)\n print(\"Policy created:\",res.read().decode())\nexcept urllib.request.HTTPError as e:\n print(\"Policy:\",e.code,e.read().decode())\nfor idx in [\"traces\",\"logs\"]:\n try:\n  d2=json.dumps({\"policy_id\":\"delete-after-30d\"}).encode()\n  r2=urllib.request.Request(ep+\"/_plugins/_ism/add/\"+idx,d2,h,method=\"POST\")\n  res2=urllib.request.urlopen(r2,context=ctx)\n  print(idx+\": attached\",res2.read().decode())\n except urllib.request.HTTPError as e2:\n  print(idx+\":\",e2.code,e2.read().decode())"]}]}' \
		--query 'tasks[0].taskArn' --output text

.PHONY: task-status
task-status: ## Check ECS task status: make task-status TASK_ID=abc123
	@$(AWS) ecs describe-tasks \
		--cluster $(CLUSTER) \
		--tasks $(TASK_ID) \
		--query 'tasks[0].{Status:lastStatus,StopCode:stopCode,Stopped:stoppedReason,Exit:containers[0].exitCode}' \
		--output table

.PHONY: task-logs
task-logs: ## Get CloudWatch logs for a task: make task-logs TASK_ID=abc123
	@stream=$$($(AWS) logs describe-log-streams \
		--log-group-name $(LOG_GROUP) \
		--order-by LastEventTime --descending --limit 30 \
		--query 'logStreams[?contains(logStreamName,`$(TASK_ID)`)].logStreamName | [0]' --output text) && \
	if [ "$$stream" = "None" ] || [ -z "$$stream" ]; then echo "No log stream found for $(TASK_ID)"; exit 1; fi && \
	echo "Stream: $$stream" && \
	$(AWS) logs get-log-events \
		--log-group-name $(LOG_GROUP) \
		--log-stream-name "$$stream" \
		--limit 50 \
		--query 'events[*].message' --output text

.PHONY: backend-logs
backend-logs: ## Tail logs for a task: make backend-logs TASK_ID=abc123
	$(AWS) logs tail $(LOG_GROUP) \
		--filter-pattern '"$(TASK_ID)"' \
		--follow --since 1h

.PHONY: svc-logs
svc-logs: ## Recent logs for a service: make svc-logs SVC=grafana
	@stream=$$($(AWS) logs describe-log-streams \
		--log-group-name $(LOG_GROUP) \
		--order-by LastEventTime --descending --limit 10 \
		--query 'logStreams[?contains(logStreamName,`$(SVC)`)].logStreamName | [0]' --output text) && \
	if [ "$$stream" = "None" ] || [ -z "$$stream" ]; then echo "No log stream found for $(SVC)"; exit 1; fi && \
	echo "Stream: $$stream" && \
	$(AWS) logs get-log-events \
		--log-group-name $(LOG_GROUP) \
		--log-stream-name "$$stream" \
		--limit 30 \
		--query 'events[*].message' --output text

.PHONY: svc-streams
svc-streams: ## List log streams for a service: make svc-streams SVC=grafana
	@$(AWS) logs describe-log-streams \
		--log-group-name $(LOG_GROUP) \
		--order-by LastEventTime --descending --limit 5 \
		--query 'logStreams[?contains(logStreamName,`$(SVC)`)].{Name:logStreamName,Last:lastEventTimestamp}' \
		--output table

.PHONY: recent-streams
recent-streams: ## List 10 most recent log streams
	@$(AWS) logs describe-log-streams \
		--log-group-name $(LOG_GROUP) \
		--order-by LastEventTime --descending --limit 10 \
		--query 'logStreams[*].logStreamName' --output text | tr '\t' '\n'

.PHONY: svc-tasks
svc-tasks: ## List recent tasks for a service: make svc-tasks SVC=grafana
	@$(AWS) ecs list-tasks --cluster $(CLUSTER) \
		--service-name goodloan-staging-$(SVC) --desired-status STOPPED \
		--query 'taskArns[0:3]' --output text | tr '\t' '\n' | while read arn; do \
		$(AWS) ecs describe-tasks --cluster $(CLUSTER) --tasks "$$arn" \
		--query 'tasks[0].{Status:lastStatus,StopCode:stopCode,Stopped:stoppedReason,Exit:containers[*].{Name:name,Exit:exitCode,Reason:reason}}' \
		--output json; done

.PHONY: backend-status
backend-status: ## Show ECS service status
	@$(AWS) ecs describe-services \
		--cluster $(CLUSTER) \
		--services $(SERVICE) \
		--query 'services[0].{Status:status,Running:runningCount,Desired:desiredCount,Deployments:deployments[*].{Status:status,Running:runningCount,Desired:desiredCount,Created:createdAt}}' \
		--output table

.PHONY: ecs-status
ecs-status: ## Show any ECS service status: make ecs-status SVC=grafana
	@$(AWS) ecs describe-services \
		--cluster $(CLUSTER) \
		--services goodloan-staging-$(SVC) \
		--query 'services[0].{Status:status,Running:runningCount,Desired:desiredCount,Events:events[0:3].{At:createdAt,Msg:message}}' \
		--output table

# --- AWS Info ---

.PHONY: sso-check
sso-check: ## Check if IAM Identity Center is active
	@$(AWS) sso-admin list-instances --output json

.PHONY: org-check
org-check: ## Check AWS Organizations status
	@$(AWS) organizations describe-organization --output json

.PHONY: amp-info
amp-info: ## Show AMP workspace ID and endpoint
	@$(AWS) amp list-workspaces --query 'workspaces[0].{Id:workspaceId,Alias:alias,Status:status.statusCode}' --output table

.PHONY: prom-query
prom-query: ## Query Prometheus: make prom-query QUERY="up"
	@ws_id=$$($(AWS) amp list-workspaces --query 'workspaces[0].workspaceId' --output text) && \
	python3 -c "\
	import json, urllib.request; \
	from botocore.session import Session; \
	from botocore.auth import SigV4Auth; \
	from botocore.awsrequest import AWSRequest; \
	url='https://aps-workspaces.$(REGION).amazonaws.com/workspaces/'+\"$$ws_id\"+'/api/v1/query?query=$(QUERY)'; \
	req=AWSRequest(method='GET', url=url); \
	SigV4Auth(Session(profile='$(AWS_PROFILE)').get_credentials(), 'aps', '$(REGION)').add_auth(req); \
	r=urllib.request.urlopen(urllib.request.Request(url, headers=dict(req.headers))); \
	print(json.dumps(json.loads(r.read()), indent=2))"

.PHONY: prom-labels
prom-labels: ## List all Prometheus metric names
	@ws_id=$$($(AWS) amp list-workspaces --query 'workspaces[0].workspaceId' --output text) && \
	python3 -c "\
	import json, urllib.request; \
	from botocore.session import Session; \
	from botocore.auth import SigV4Auth; \
	from botocore.awsrequest import AWSRequest; \
	url='https://aps-workspaces.$(REGION).amazonaws.com/workspaces/'+\"$$ws_id\"+'/api/v1/label/__name__/values'; \
	req=AWSRequest(method='GET', url=url); \
	SigV4Auth(Session(profile='$(AWS_PROFILE)').get_credentials(), 'aps', '$(REGION)').add_auth(req); \
	r=urllib.request.urlopen(urllib.request.Request(url, headers=dict(req.headers))); \
	print(json.dumps(json.loads(r.read()), indent=2))"

# --- SOPS ---

.PHONY: sops-encrypt
sops-encrypt: ## Encrypt a SOPS file in-place: make sops-encrypt FILE=terraform/staging/secrets.enc.yaml
	AWS_PROFILE=$(AWS_PROFILE) sops encrypt -i $(FILE)

.PHONY: sops-decrypt
sops-decrypt: ## Decrypt a SOPS file to stdout: make sops-decrypt FILE=terraform/staging/secrets.enc.yaml
	AWS_PROFILE=$(AWS_PROFILE) sops decrypt $(FILE)

.PHONY: sops-edit
sops-edit: ## Edit a SOPS file in-place: make sops-edit FILE=terraform/staging/secrets.enc.yaml
	AWS_PROFILE=$(AWS_PROFILE) sops edit $(FILE)

# --- S3 ---

.PHONY: s3-buckets
s3-buckets: ## List all S3 buckets
	@$(AWS) s3 ls

.PHONY: s3-ls
s3-ls: ## List S3 path: make s3-ls PATH=s3://bucket/prefix/
	@$(AWS) s3 ls '$(PATH)' --human-readable

.PHONY: s3-ls-recursive
s3-ls-recursive: ## Recursive list S3 path: make s3-ls-recursive PATH=s3://bucket/prefix/
	@$(AWS) s3 ls '$(PATH)' --recursive --human-readable --summarize

# --- RDS Prod Copy (for staging tests) ---

PROD_DB_ID     := goodloan-db-prod
SNAPSHOT_ID    := goodloan-prod-snapshot-backfill
TEMP_DB_ID     := goodloan-staging-prod-copy
STG_SUBNET_GRP := goodloan-staging-db-subnet-group
STG_RDS_SG     := sg-023caebd5e8040019

.PHONY: db-verify-prod
db-verify-prod: ## List RDS instances to confirm prod identifier
	@$(AWS) rds describe-db-instances \
		--query 'DBInstances[*].[DBInstanceIdentifier,Endpoint.Address,EngineVersion]' \
		--output table

.PHONY: db-snapshot-prod
db-snapshot-prod: ## Create snapshot of production DB
	$(AWS) rds create-db-snapshot \
		--db-instance-identifier $(PROD_DB_ID) \
		--db-snapshot-identifier $(SNAPSHOT_ID) && \
	echo "Waiting for snapshot to become available..." && \
	$(AWS) rds wait db-snapshot-available \
		--db-snapshot-identifier $(SNAPSHOT_ID) && \
	echo "Snapshot $(SNAPSHOT_ID) is ready"

.PHONY: db-restore-staging
db-restore-staging: ## Restore prod snapshot as temp instance in staging VPC
	$(AWS) rds restore-db-instance-from-db-snapshot \
		--db-instance-identifier $(TEMP_DB_ID) \
		--db-snapshot-identifier $(SNAPSHOT_ID) \
		--db-subnet-group-name $(STG_SUBNET_GRP) \
		--vpc-security-group-ids $(STG_RDS_SG) \
		--db-instance-class db.t3.micro \
		--no-multi-az \
		--no-publicly-accessible && \
	echo "Waiting for temp instance to become available..." && \
	$(AWS) rds wait db-instance-available \
		--db-instance-identifier $(TEMP_DB_ID) && \
	echo "Temp instance endpoint:" && \
	$(AWS) rds describe-db-instances \
		--db-instance-identifier $(TEMP_DB_ID) \
		--query 'DBInstances[0].Endpoint.Address' --output text

.PHONY: db-vpc-routes
db-vpc-routes: ## Show VPN client routes (10.0.5.0/24) in private route tables
	@$(AWS) ec2 describe-route-tables \
		--filters "Name=vpc-id,Values=vpc-0f71e2f40ac05e2aa" "Name=route.destination-cidr-block,Values=10.0.5.0/24" \
		--query 'RouteTables[*].{RTB:RouteTableId,Routes:Routes[?DestinationCidrBlock==`10.0.5.0/24`].{Dest:DestinationCidrBlock,Via:NetworkInterfaceId,State:State}}' \
		--output json

.PHONY: db-sg-rules
db-sg-rules: ## Show inbound rules for staging RDS security group
	@$(AWS) ec2 describe-security-groups --group-ids $(STG_RDS_SG) \
		--query 'SecurityGroups[0].IpPermissions[*].{Proto:IpProtocol,From:FromPort,To:ToPort,CIDR:IpRanges[*].CidrIp,SG:UserIdGroupPairs[*].GroupId}' \
		--output table

.PHONY: db-reset-password
db-reset-password: ## Reset temp instance master password: make db-reset-password DB_PASS=newpass
	$(AWS) rds modify-db-instance \
		--db-instance-identifier $(TEMP_DB_ID) \
		--master-user-password '$(DB_PASS)' \
		--apply-immediately && \
	echo "Password reset initiated (may take a few minutes to apply)"

.PHONY: db-temp-status
db-temp-status: ## Show temp instance status and pending modifications
	@$(AWS) rds describe-db-instances \
		--db-instance-identifier $(TEMP_DB_ID) \
		--query 'DBInstances[0].{Status:DBInstanceStatus,Pending:PendingModifiedValues}' \
		--output json

.PHONY: db-prod-info
db-prod-info: ## Show prod DB VPC, security groups, and connection details
	@$(AWS) rds describe-db-instances \
		--db-instance-identifier $(PROD_DB_ID) \
		--query 'DBInstances[0].{VPC:DBSubnetGroup.VpcId,SGs:VpcSecurityGroups[*].VpcSecurityGroupId,SubnetGroup:DBSubnetGroup.DBSubnetGroupName,Endpoint:Endpoint.Address,User:MasterUsername,DBName:DBName}' \
		--output json

.PHONY: db-prod-public
db-prod-public: ## Check if prod DB is publicly accessible
	@$(AWS) rds describe-db-instances \
		--db-instance-identifier $(PROD_DB_ID) \
		--query 'DBInstances[0].{PubliclyAccessible:PubliclyAccessible,Address:Endpoint.Address,Port:Endpoint.Port}' \
		--output json

.PHONY: db-prod-sg-rules
db-prod-sg-rules: ## Show inbound rules for prod RDS security group: make db-prod-sg-rules SG_ID=sg-xxx
	@$(AWS) ec2 describe-security-groups --group-ids $(SG_ID) \
		--query 'SecurityGroups[0].IpPermissions[*].{Proto:IpProtocol,From:FromPort,To:ToPort,CIDR:IpRanges[*].CidrIp,SG:UserIdGroupPairs[*].GroupId}' \
		--output table

.PHONY: secrets-list-prod
secrets-list-prod: ## List production-related secrets
	@$(AWS) secretsmanager list-secrets \
		--query 'SecretList[?contains(Name,`prod`) || contains(Name,`production`)].Name' \
		--output json

.PHONY: db-cleanup-staging
db-cleanup-staging: ## Delete temp instance and snapshot
	$(AWS) rds delete-db-instance \
		--db-instance-identifier $(TEMP_DB_ID) \
		--skip-final-snapshot && \
	echo "Deleting snapshot..." && \
	$(AWS) rds delete-db-snapshot \
		--db-snapshot-identifier $(SNAPSHOT_ID) && \
	echo "Cleanup complete"

# --- Terraform ---

TF_DIR         := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))terraform/staging

.PHONY: tf-plan
tf-plan: ## Terraform plan: make tf-plan [TARGET=module.xxx]
	cd $(TF_DIR) && $(AWS) sts get-caller-identity > /dev/null && \
	terraform plan $(if $(TARGET),-target='$(TARGET)',) -no-color

.PHONY: tf-apply
tf-apply: ## Terraform apply: make tf-apply [TARGET=module.xxx]
	cd $(TF_DIR) && $(AWS) sts get-caller-identity > /dev/null && \
	terraform apply $(if $(TARGET),-target='$(TARGET)',) -auto-approve -no-color

.PHONY: help
help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-25s\033[0m %s\n", $$1, $$2}'

.DEFAULT_GOAL := help
