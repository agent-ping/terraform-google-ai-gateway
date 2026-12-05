# Upgrades, rollback and removal

## Upgrade LiteLLM

1. Read the upstream release notes for every version between the pinned one and the target, looking for schema changes, guardrail changes and entrypoint changes.
2. Resolve the new digest and, ideally, verify its signature (`docs/compatibility.md` has the command).
3. Take an on-demand Cloud SQL backup:
   ```sh
   gcloud sql backups create --instance "$(terraform output -raw database_instance)"
   ```
4. Set `runtime.image` to the new digest, in a non-production environment first.
5. `terraform plan -out=tfplan` and review. Expect the migration job, its runner and the service to change, and nothing else.
6. `terraform apply tfplan`. The migration job runs to completion before the new revision is created. If it fails, the apply stops and the old revision keeps serving.
7. Run the smoke and guardrail tests.

Upgrading the module itself follows the same steps. Read `CHANGELOG.md` first; any change that would replace the database, the secrets or the load balancer address will be called out there.

## Roll back

Schema migrations only go forward. Rolling the image back is safe only if the older release can run against the newer schema, which upstream does not promise.

- **Image only, schema unchanged:** set `runtime.image` back to the previous digest and apply, or shift traffic to the previous revision in Cloud Run.
- **Schema changed:** restore the database from the backup taken in step 3, then deploy the previous digest. Keys and spend recorded after the backup are lost.

Restore into a new instance and verify it before pointing the gateway at it:

```sh
gcloud sql backups list --instance "<instance>"
gcloud sql backups restore "<backup-id>" --restore-instance "<instance>"
```

The restore and rollback paths have not been rehearsed for this module. Rehearse them in a sandbox before you depend on them.

## Remove a deployment

Removal deletes the database and every key in it.

1. Production sets deletion protection. Turn it off deliberately and apply:
   ```hcl
   persistence = { deletion_protection = false }
   ```
2. `terraform plan -destroy -out=tfplan`, review that only gateway resources are listed, then `terraform apply tfplan`.

Things that remain or need attention:

- Resources you supplied (network, secrets, database, Model Armor template) are not deleted. Accessor bindings the module added to your secrets are removed.
- Enabled APIs stay enabled.
- If the module created the network, the first destroy can fail on the subnet with "already being used by ... serverless-ipv4". Cloud Run holds its VPC address for a while after the service is deleted (up to a couple of hours). Everything billable is already gone at that point; run the destroy again later to remove the subnet and network.
- The private services connection is abandoned rather than deleted, because Google refuses to delete it straight after the database is removed. It goes when the network is deleted.
- Cloud SQL keeps the instance name reserved for about a week; the module's random suffix avoids a clash on re-creation.
- The private services connection can fail to delete while Google still holds addresses in the range. Retry later.
- The state bucket is yours and is not touched.
