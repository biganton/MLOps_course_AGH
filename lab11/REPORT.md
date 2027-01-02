# Lab 11 - report

Antoni Smółka, AWS Academy Learner Lab, region `us-east-1`

Code: https://github.com/biganton/MLOps_course_AGH (workflows in `.github/workflows/`, lab code in `lab11/`,
logs in `lab11/logs/`)

## Exercise 1 - setup

`uv sync --group integration`, then ruff found 5 issues in the shipped code (unused imports `json` and
`pytest`, import order, trailing whitespace, a too long line). `ruff format .` + `ruff check . --fix` fixed
all of them and pytest passed (commit `d727222 Lab11: ruff fixes`):

![ruff and pytest locally](screenshots/01_ruff_pytest.png)

`ruff format .` also reformatted the code blocks in `LAB_INSTRUCTION.md`, so I reverted that file.

GitHub repository secrets (AWS keys from the Learner Lab):

![Repository secrets](screenshots/02_secrets.png)

ECR repository (`logs/02_ecr_repository.txt`):

```text
$ aws ecr create-repository --repository-name sentiment-app-onnx --region us-east-1
344758105626.dkr.ecr.us-east-1.amazonaws.com/sentiment-app-onnx
```

Before the real workflow I ran the hello world one to see how Actions work:

![Hello world workflow](screenshots/03_hello_world.png)

## Exercise 2 - integration job

`.github/workflows/ci_cd_workflow.yaml`, `on: workflow_dispatch`, job `integration`: show run info and region,
checkout, setup uv, `uv sync --only-group integration`, `ruff check .`, `pytest tests/ -v`.

The first run failed on `Show run info`:

```text
An error occurred trying to start process '/usr/bin/bash' with working directory
'/home/runner/work/MLOps_course_AGH/MLOps_course_AGH/lab11'. No such file or directory
```

The instruction puts `Show run info` and `Show region` before the checkout, but `defaults.run.working-directory`
is `lab11`, and that folder doesn't exist yet before the checkout. I gave these two steps
`working-directory: ${{ github.workspace }}` and then the job was green:

![Integration job](screenshots/04_integration_green.png)

## Exercise 3 - model, ONNX, Docker image

Job `deployment` with `needs: integration`, so it runs only if lint and tests pass. It installs only the
`deployment` group (torch CPU, transformers, onnx), downloads `MoritzLaurer/deberta-v3-base-zeroshot-v2.0`,
exports it to ONNX, logs in to ECR and builds and pushes the image with the tag `github.sha`.

In the first full run this worked, but then `sam deploy` failed (below). The image in ECR was not a single
image but an image index:

```text
application/vnd.oci.image.index.v1+json
 - linux/amd64 image manifest
 - attestation-manifest (platform unknown/unknown)
```

The new Docker on the runner adds provenance attestations by default, and Lambda doesn't accept this. So the
build is now `docker build --provenance=false --sbom=false ...` and the pushed image is a normal single image
(about 785 MB).

## Exercise 4 - Lambda deploy

After the build: `recover_rollback.sh`, `resolve_lambda_role.sh` (with `id: lambda_role`, the ARN goes to
`$GITHUB_OUTPUT`) and `sam_deploy.sh` with `IMAGE_URI = registry/sentiment-app-onnx:${{ github.sha }}` and
`LAMBDA_ROLE_ARN = ${{ steps.lambda_role.outputs.role_arn }}`.

The first `sam deploy` failed:

```text
CREATE_FAILED  AWS::Lambda::Function  SentimentFunction  "The image manifest, config or layer media type
for the source image ...sentiment-app-onnx:9bf5afc... is not supported."
ROLLBACK_COMPLETE  AWS::CloudFormation::Stack  sentiment-app-stack
```

This is the attestation problem from Exercise 3. After the fix, in the next run `recover_rollback.sh` found the
stack in `ROLLBACK_COMPLETE` and deleted it (the step took 37 s), so it did exactly what it's there for, and
then `sam deploy` created the stack:

![Green run](screenshots/05_deployment_green.png)

![sam deploy outputs with ApiUrl](screenshots/06_sam_output.png)

## Exercise 5 - verify

`ApiUrl` from the `Deploy with AWS SAM` output: `https://prrv2952jh.execute-api.us-east-1.amazonaws.com/predict`

![curl](screenshots/07_curl.png)

All my requests are in `logs/03_curl.txt`. The first two requests after the deploy returned
`503 Service Unavailable` after 30 s, the third one already worked. That's the cold start: the Lambda log says
`Init Duration: 9999.34 ms, Status: timeout`, so loading the image and the ~700 MB ONNX model didn't fit into
the 10 s init phase, and the HTTP API waits at most 30 s for the Lambda. When the Lambda is warm it answers in
about 3 s (the model runs 3 times per request, once for each label, on CPU):

| Text | Label | Time (warm) |
|---|---|---|
| MLOps is amazing! | positive | 3.10 s |
| The deployment failed again and nobody knows why. | negative | 3.14 s |
| The meeting is at 10 am. | neutral | 2.96 s |

Funny one: "I am bald :(" is `neutral`, so the model doesn't care about the emoticon much.

## Cleanup

Deleted the stack `sentiment-app-stack` (Lambda, HTTP API), the ECR repository with `--force` and the Lambda
log group. Check (`logs/04_cleanup_check.txt`):

```text
$ aws cloudformation describe-stacks --stack-name sentiment-app-stack --region us-east-1
An error occurred (ValidationError) ... Stack with id sentiment-app-stack does not exist
$ aws ecr describe-repositories --region us-east-1 --query "repositories[].repositoryName"
[]
$ aws lambda list-functions --region us-east-1 --query "Functions[?starts_with(FunctionName, 'sentiment')].FunctionName"
[]
$ aws apigatewayv2 get-apis --region us-east-1 --query "Items[].Name"
[]
$ aws logs describe-log-groups --log-group-name-prefix /aws/lambda/sentiment --region us-east-1 --query "logGroups[].logGroupName"
[]
```
