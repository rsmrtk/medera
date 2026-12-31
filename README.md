# medera

Medera is an electronic medical records system: OpenMRS 3 with Medera branding, packaged for Kubernetes.

- `deploy/base`: backend, frontend, MariaDB, routes, rate limits and network policies.
- `deploy/base/app/branding`: logo, favicon, colours and the script that applies them. Upstream images are used unchanged, so their signatures stay valid.
- `deploy/components/dr`: database replica, point-in-time recovery, full backups, DR canary and the weekly restore test.
- `e2e`: browser test for login, patient registration and search.

`medera-envs` deploys `deploy/` to staging and prod by commit SHA. Names that belong to OpenMRS itself stay as they are: the `/openmrs` URL path, the `openmrs` database schema and user, and upstream image names.

Only synthetic patient data is used.

## Changing the application

1. Open a pull request into `staging`. CI runs the checks from `medera-workflow`.
2. After the merge, run `scripts/promote.sh staging` in `medera-envs`. Argo CD deploys the new SHA to staging.
3. When staging is healthy, fast-forward `master` to `staging` and run `scripts/promote.sh prod`. Prod gets the SHA that was tested on staging.
