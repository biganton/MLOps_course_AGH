# Lab 10 - Terraform - report

Antoni Smółka, Terraform 1.9.2, AWS Academy Learner Lab

Code: https://github.com/biganton/MLOps_course_AGH/tree/master/lab10

| Folder | What |
|---|---|
| `github/` | GitHub repository + Exercise 1 refactor |
| `aliases/` | provider aliases, buckets in two regions |
| `s3_multiregion/` | Exercise 2 |
| `s3_modules/` | Exercise 3 (module in `modules/s3_bucket/`) |
| `logs/` | full outputs of `terraform apply` / `destroy` |

## GitHub repository

`terraform plan` showed `1 to add`, then `terraform apply` created the repository:

```text
github_repository.example: Creating...
github_repository.example: Creation complete after 9s [id=terraform-managed-repo]

Apply complete! Resources: 1 added, 0 changed, 0 destroyed.

Outputs:

repository_url = "https://github.com/biganton/terraform-managed-repo"
```

![Private repository created by Terraform](screenshots/01_github_repo.png)

## Exercise 1 - GitHub refactor

I split the code into `main.tf` (terraform block + provider), `repository.tf` (local + repository),
`variables.tf` (with the new `publicly_visible` bool, default `false`) and `outputs.tf`.

```hcl
locals {
  visibility = var.publicly_visible ? "public" : "private"
}
```

After the refactor `terraform plan` said `No changes`, so moving code between files didn't change anything.
Then I ran `terraform apply -var="publicly_visible=true"` and the repo was updated in place:

```text
  ~ update in-place
      ~ visibility                  = "private" -> "public"
Apply complete! Resources: 0 added, 1 changed, 0 destroyed.
```

![Repository is public now](screenshots/02_github_repo_public.png)

At the end `terraform destroy` removed it (`logs/03_github_destroy.txt`).

## Aliases

Two `aws` providers: the default one in `us-east-1` and one with `alias = "us_west_2"`. The second bucket uses
`provider = aws.us_west_2`.

![Buckets from the aliases example in two regions](screenshots/03_aliases_buckets.png)

Both buckets were created by Terraform in the right regions, but `apply` ended with an error right after
`Creating...`:

```text
Error: reading S3 Bucket (asmolka-lab10-aliases-us-east-1) object lock configuration: ... AccessDenied:
... is not authorized to perform: s3:GetBucketObjectLockConfiguration ... with an explicit deny in a service
control policy
```

After creating a bucket, `aws_s3_bucket` always reads its Object Lock config, and AWS Academy blocks this for
the whole organization. I checked AWS provider versions 3.x, 4.x, 5.x and 6.x and all of them do the same. So in
the next exercises I create the bucket itself with `awscc_s3_bucket` (the official Cloud Control provider from
HashiCorp, it doesn't read Object Lock) and everything else (versioning, lifecycle, replication) still with the
normal `aws` provider. Aliases work the same way for `awscc`.

## Exercise 2 - multi-region buckets

- regions from `var.regions = ["us-east-1", "us-west-2"]`, one default provider and one alias for each of
  `aws` and `awscc`
- unique names: `${prefix}-${region}-${random_id hex}`, e.g. `asmolka-lab10-us-east-1-12eace06`
- versioning enabled on both buckets
- lifecycle rule: after 90 days to `GLACIER_IR` (Glacier Instant Retrieval)
- replication settings as variables (`enable_replication`, `replication_role_name`): objects from the
  us-east-1 bucket are replicated to us-west-2, using `LabRole`. The replication resource has
  `count = var.enable_replication ? 1 : 0`, so with `false` it's not created at all
- outputs: bucket ARNs, regions and replication status

```text
Apply complete! Resources: 9 added, 0 changed, 0 destroyed.

Outputs:

bucket_arns = {
  "us-east-1" = "arn:aws:s3:::asmolka-lab10-us-east-1-12eace06"
  "us-west-2" = "arn:aws:s3:::asmolka-lab10-us-west-2-bf6aec20"
}
bucket_regions = {
  "asmolka-lab10-us-east-1-12eace06" = "us-east-1"
  "asmolka-lab10-us-west-2-bf6aec20" = "us-west-2"
}
replication_status = {
  "asmolka-lab10-us-east-1-12eace06" = "source, replicates to asmolka-lab10-us-west-2-bf6aec20"
  "asmolka-lab10-us-west-2-bf6aec20" = "replica of asmolka-lab10-us-east-1-12eace06"
}
```

![All buckets](screenshots/04_s3_buckets.png)

![Lifecycle and replication rules of the us-east-1 bucket](screenshots/05_s3_management.png)

To check the replication I uploaded `hello.txt` to the us-east-1 bucket. After about 30 s it was in the
us-west-2 bucket with the status `REPLICA` (and `COMPLETED` on the source):

![Replicated file in us-west-2](screenshots/06_s3_replica.png)

## Exercise 3 - modules

The bucket, versioning and lifecycle are now in `modules/s3_bucket/` (`main.tf`, `variables.tf`,
`outputs.tf`), and the root just calls the module twice. The us-west-2 call passes the alias providers and a
different `lifecycle_days`:

```hcl
module "s3_us_west_2" {
  source = "./modules/s3_bucket"
  providers = {
    aws   = aws.us_west_2
    awscc = awscc.us_west_2
  }
  bucket_name_prefix = var.bucket_name_prefix
  region             = var.regions[1]
  random_suffix      = random_id.bucket_suffix[1].hex
  lifecycle_days     = 30
}
```

```text
module.s3_us_west_2.awscc_s3_bucket.this: Creation complete after 16s [id=asmolka-lab10-mod-us-west-2-752bbfdb6d97]
module.s3_us_east_1.awscc_s3_bucket.this: Creation complete after 26s [id=asmolka-lab10-mod-us-east-1-c97809ad02d9]
...
Apply complete! Resources: 8 added, 0 changed, 0 destroyed.
```

![Module bucket in us-east-1: GLACIER after 90 days (default)](screenshots/07_modules_lifecycle_east.png)

![Module bucket in us-west-2: GLACIER after 30 days](screenshots/08_modules_lifecycle_west.png)

Is it better? Yes. In Exercise 2 every region needs 3 almost identical resource blocks, so adding a region
means copying ~40 lines and changing names in a few places, and it's easy to forget something. With the module
a region is one short `module` block, and a change (e.g. a new rule) is done once in the module for all
buckets. The only thing that still repeats is the provider per region, because Terraform can't create
providers in a loop.

## Cleanup

Before `destroy` I deleted `hello.txt` (all versions) from the Exercise 2 buckets, because a versioned bucket
with objects can't be deleted. Then:

```text
s3_multiregion: Destroy complete! Resources: 9 destroyed.
s3_modules:     Destroy complete! Resources: 8 destroyed.
aliases:        Destroy complete! Resources: 2 destroyed.   (with -refresh=false, because of the Object Lock error)
```

Check (`logs/11_cleanup_check.txt`):

```text
$ aws s3api list-buckets --query "Buckets[?starts_with(Name, 'asmolka')].Name"
[]
$ terraform -chdir=aliases state list
$ terraform -chdir=s3_multiregion state list
$ terraform -chdir=s3_modules state list
$ terraform -chdir=github state list
$ curl -s -o /dev/null -w "%{http_code}" https://github.com/biganton/terraform-managed-repo
404
```
