# MERN login on ECS

## 1-2. Run with Docker
    cp .env.example .env      # change the values
    docker compose up --build
Open http://localhost:8080 and sign in with ADMIN_USER / ADMIN_PASSWORD.
The user is created on first start. To reset: docker compose down -v

## 3. Git and GitHub (create an empty repo first)
    git init -b main && git add . && git commit -m "Initial app"
    git remote add origin https://github.com/OWNER/REPO.git
    git push -u origin main
Check the Actions tab: "test" runs, "deploy" is skipped for now.

## 4. Terraform (needs AWS CLI configured)
Get your subject prefix (new repos include numeric IDs):
    gh api /repos/OWNER/REPO/actions/oidc/customization/sub
Copy sub_claim_prefix. If it is absent, use repo:OWNER/REPO
    cd terraform
    terraform init
    terraform apply   # asks for password, prefix, and your IP as x.x.x.x/32
Commit .terraform.lock.hcl, never the state file (it holds your secrets).

## 5. Deploy
GitHub > Settings > Secrets and variables > Actions > Variables:
add AWS_ROLE_ARN = the github_role_arn output. Re-run the workflow.
ECS console > cluster mern > Tasks > your task > Public IP. Open http://IP
The IP changes on every deployment.

## 6. Clean up
    terraform destroy
addig
