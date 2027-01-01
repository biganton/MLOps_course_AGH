# Lab 9 - report

Antoni Smółka, AWS Academy Learner Lab, region `us-east-1`

## Exercise 1 - image in ECR

![ECR repository with the v1 image](screenshots/ex1_ecr.png)

**Why a new tag for every release instead of overwriting `latest`?**

`v1` always means the same image, so I know what code is running. With `latest` every new task takes whatever
was pushed last, so two tasks of the same service can end up with different code, and even changing an env
variable can deploy new code by accident. Rollback is also easier with tags, I just set `v1` back in the task
definition. With `latest` the old image is gone.

## Exercise 2 - S3 and the task definition

Index: `s3://arxiv-search-index-344758105626/index/index.parquet`.

![Task definition arxiv-search:1, JSON tab](screenshots/ex2_task_definition.png)

Task definition JSON:

```json
{
  "taskDefinitionArn": "arn:aws:ecs:us-east-1:344758105626:task-definition/arxiv-search:1",
  "containerDefinitions": [
    {
      "name": "app",
      "image": "344758105626.dkr.ecr.us-east-1.amazonaws.com/arxiv-search:v1",
      "cpu": 0,
      "portMappings": [
        {
          "containerPort": 8000,
          "hostPort": 8000,
          "protocol": "tcp",
          "name": "app-8000-tcp",
          "appProtocol": "http"
        }
      ],
      "essential": true,
      "environment": [
        {
          "name": "INDEX_URI",
          "value": "s3://arxiv-search-index-344758105626/index/index.parquet"
        }
      ],
      "environmentFiles": [],
      "mountPoints": [],
      "volumesFrom": [],
      "ulimits": [],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/arxiv-search",
          "awslogs-create-group": "true",
          "awslogs-region": "us-east-1",
          "awslogs-stream-prefix": "ecs"
        },
        "secretOptions": []
      },
      "systemControls": []
    }
  ],
  "family": "arxiv-search",
  "taskRoleArn": "arn:aws:iam::344758105626:role/LabRole",
  "executionRoleArn": "arn:aws:iam::344758105626:role/LabRole",
  "networkMode": "awsvpc",
  "revision": 1,
  "volumes": [],
  "status": "ACTIVE",
  "requiresAttributes": [
    {"name": "com.amazonaws.ecs.capability.logging-driver.awslogs"},
    {"name": "ecs.capability.execution-role-awslogs"},
    {"name": "com.amazonaws.ecs.capability.ecr-auth"},
    {"name": "com.amazonaws.ecs.capability.docker-remote-api.1.19"},
    {"name": "com.amazonaws.ecs.capability.task-iam-role"},
    {"name": "ecs.capability.execution-role-ecr-pull"},
    {"name": "com.amazonaws.ecs.capability.docker-remote-api.1.18"},
    {"name": "ecs.capability.task-eni"},
    {"name": "com.amazonaws.ecs.capability.docker-remote-api.1.29"}
  ],
  "placementConstraints": [],
  "compatibilities": ["EC2", "MANAGED_INSTANCES", "FARGATE"],
  "runtimePlatform": {
    "cpuArchitecture": "X86_64",
    "operatingSystemFamily": "LINUX"
  },
  "requiresCompatibilities": ["FARGATE"],
  "cpu": "512",
  "memory": "1024",
  "registeredAt": "2026-12-27T23:19:43.469Z",
  "registeredBy": "arn:aws:sts::344758105626:assumed-role/voclabs/user4991756=Antoni_Sm____ka",
  "enableFaultInjection": false,
  "tags": []
}
```


**Which role pulls the image, and which one downloads the index?**

The image is pulled by ECS with the task execution role (it also sends the logs), before the app even starts.
The index is downloaded by the app itself (boto3) with the task role. In Learner Lab both are just `LabRole`.

**What happens if the task role can't read the bucket?**

The image still gets pulled and the container starts, but the index download fails with `AccessDenied`. The app
crashes before `/health` starts working, the task stops, and ECS keeps starting new ones that crash the same way.
In the end the circuit breaker marks the deployment as failed.

## Exercise 3 - network

![Resource map of arxiv-search-vpc](screenshots/ex3_resource_map.png)

| Route table | Subnets | `0.0.0.0/0` goes to |
|---|---|---|
| `arxiv-search-rtb-public` | both public subnets | internet gateway |
| `arxiv-search-rtb-private1-us-east-1a` | private subnet 1a | NAT Gateway |
| `arxiv-search-rtb-private2-us-east-1b` | private subnet 1b | NAT Gateway (the same one, in 1a) |

![Security group arxiv-search-alb](screenshots/ex3_sg_alb.png)

- `arxiv-search-alb`: inbound port 80 from `0.0.0.0/0`
- `arxiv-search-tasks`: inbound port 8000 only from the `arxiv-search-alb` security group

**Which traffic of our app goes through the NAT Gateway?**

Only the connections that the tasks open themselves, so pulling the image from ECR, downloading the model
(Hugging Face) and the index (S3), and sending logs to CloudWatch. User requests don't go through NAT, they come
through the internet gateway to the load balancer, and the ALB talks to the tasks inside the VPC.

**Someone knows the private IP of a task. What stops them from sending a request to it?**

First, the IP is private (`10.0.x.x`) so you can't reach it from the internet, and NAT only works for
connections going out. Second, the security group of the tasks lets in only port 8000 and only from the ALB.

## Exercise 4 - load balancer and the ECS service

ALB on port 80, target group with health check `/health` (healthy 2, unhealthy 3, interval 15 s), service with
2 tasks in the private subnets, circuit breaker with rollback, grace period 60 s.

![ECS service with 2 running tasks](screenshots/ex4_service.png)

![Target group with two healthy targets](screenshots/ex4_targets_healthy.png)

Search through the load balancer:

```text
$ curl "$ALB/search?q=speculative+decoding&k=3"
{"took_ms":47.15,"results":[{"id":"2610.08678","title":"Secure Speculative Decoding for Large Language Models","url":"https://arxiv.org/abs/2610.08678","published":"2026-10","categories":"cs.CR cs.AI cs.LG","score":0.6472},{"id":"2602.13836","title":"Speculative Decoding with a Speculative Vocabulary","url":"https://arxiv.org/abs/2602.13836","published":"2026-02","categories":"cs.CL","score":0.6292},{"id":"2608.08721","title":"LibraSpec: Dynamic Diffusion-Based Speculative Decoding via Marginal-Gain-Driven Optimization","url":"https://arxiv.org/abs/2608.08721","published":"2026-08","categories":"cs.CL cs.AI","score":0.5821}]}
$ curl "$ALB/version"
{"version":"v1","model":"minishlab/blink-8M@593ed556","papers":76661,"index_built_at":"2026-12-25T23:06:55Z"}
```

Startup times (Logs Insights):

![Startup times in Logs Insights](screenshots/ex4_startup.png)

| | model_seconds | index_seconds |
|---|---|---|
| task in us-east-1a | 1.08 | 4.22 |
| task in us-east-1b | 0.93 | 4.30 |
| laptop, without Docker | 0.05 | 0.65 |

In AWS the whole start (Fargate, pulling the image, model, index) took around 35 s. On the laptop it was way
faster because the model was already cached and the index was on disk. I also tried the `linux/amd64` container
locally but on my M2 Mac it didn't start even after 8 minutes, x86 emulation with 0.5 CPU is just too slow.

**What happens to a task that needs 70 s to start if the grace period is 0?**

Until the app is ready `/health` doesn't answer, so after 3 failed checks (~45 s) the task is unhealthy. With
grace period 0 ECS kills it right away and starts a new one, which gets killed too, and so on. There is never a
healthy task and the circuit breaker fails the deployment. With 60 s it's fine.

## Exercise 5 - autoscaling and load test

Auto scaling: min 1, max 4 tasks, target tracking `cpu-50` on `ECSServiceAverageCPUUtilization`, target 50,
scale-out cooldown 30 s, scale-in cooldown 120 s.

**Prediction.** 20 users should send about 18 req/s, and one task does ~3 req/s at 50% CPU, so it would need
around 6 tasks. Max is 4, so I expected it to go to 4 tasks and still be above 50% CPU.

Test: 3 users for 5 min, then 20 users (ramp up 1/s) for 10 min. My first run got broken because the laptop
went to sleep in the middle, so I did it again, the numbers are from the second run.

![Locust: requests per second, response times and users](screenshots/ex5_locust.png)

![CloudWatch: healthy tasks, CPU and p95 latency](screenshots/ex5_cloudwatch.png)

| Phase | Tasks | CPU | req/s | p95 Locust | p95 ALB | p95 app |
|---|---|---|---|---|---|---|
| 3 users | 1 | 28% | 2.4 | ~300 ms | ~240 ms | ~220 ms |
| 20 users | 1 | 100% | 7 | ~3 s | ~3 s | ~2.9 s |
| 20 users | 2 | 86% | 14 | ~1 s | 0.81 s | 0.72 s |
| 20 users | 4 | 46% | 16 | ~400 ms | 248 ms | 222 ms |

6369 requests, 0 failures.

**How many tasks with 20 users, and how long until each new healthy task?**

It went 1 -> 2 -> 4, so it hit the max like I predicted. The 2nd task was healthy ~7 min after the 20 users
started, the 3rd and 4th ~9 min after. The task itself starts in about a minute, most of the time is waiting for
the alarm (3 minutes above 50%) and the CPU metric is also a bit delayed.

The prediction wasn't fully right though. One task never got 18 req/s, because a Locust user waits for the
response before sending the next one, so when the task was at 100% the users just got slower (7 req/s, p95 ~3 s).
With 4 tasks CPU dropped to around 50%, so 4 was actually enough.

**p95 latency from Locust, the ALB and the app. Order and differences.**

Locust > ALB > app. `took_ms` in the app is only the search itself, the ALB also counts the rest of the request
in the container (FastAPI, JSON etc.), and Locust adds the network from Poland to `us-east-1` and back (~130 ms).
With 1 overloaded task all three were around 3 s, because basically all the time was spent waiting inside the
task. With 4 tasks it's easier to see: 222 ms app, 248 ms ALB, ~400 ms Locust.

**Why does scale-in wait much longer than scale-out?**

Because removing tasks too early hurts more than adding them too early. If traffic drops for a moment and the
service scales in, the next spike hits too few tasks and it takes minutes to get them back. One extra task for a
while is just a few cents. That's why scale-out needs 3 min above 50% and scale-in 15 min below 45%. I didn't
wait for scale-in after the test, but earlier I saw it go from 2 to 1 task after ~24 min with no traffic.

## Cleanup

I deleted everything with the AWS CLI, in the order from the instruction: auto scaling and the service, cluster,
task definition, ALB and target group, NAT Gateway and its Elastic IP, the VPC (security groups, subnets, route
tables, internet gateway), ECR repo, S3 bucket and the log group.

Checks (all empty):

```text
$ aws ecs list-clusters --query "clusterArns"
[]
$ aws elbv2 describe-load-balancers --query "LoadBalancers[].LoadBalancerName"
[]
$ aws ec2 describe-nat-gateways --filter Name=state,Values=pending,available --query "NatGateways[].NatGatewayId"
[]
$ aws ec2 describe-addresses --query "Addresses[].PublicIp"
[]
$ aws ecr describe-repositories --query "repositories[].repositoryName"
[]
$ aws s3api list-buckets --query "Buckets[?starts_with(Name, 'arxiv-search')].Name"
[]
$ aws logs describe-log-groups --log-group-name-prefix /ecs/arxiv-search --query "logGroups[].logGroupName"
[]
```
