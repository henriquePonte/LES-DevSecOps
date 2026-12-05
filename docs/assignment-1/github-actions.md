# Phase 4 – Basic CI/CD Pipeline

A GitHub Actions workflow (`hello-world.yml`) was created to run automatically on push. It contains two jobs running on Ubuntu:

- **hello:** creates a file containing "Hello, DevSecOps!" and uploads it as an artifact.
- **report:** downloads the artifact and displays its content.

The `needs: hello` property ensures that the second job only runs after the first completes successfully.

Three GitHub Actions were used:

| Action | Purpose |
|---|---|
| `actions/checkout@v5` | Retrieves the repository code. |
| `actions/upload-artifact@v6` | Uploads the generated file. |
| `actions/download-artifact@v7` | Downloads the generated file. |


## Results

The workflow completed successfully in 22 seconds, confirming that both jobs and the artifact transfer worked as expected.

![Workflow execution](evidence/github-actions/01-workflow-success.png)

![Hello job](evidence/github-actions/02-hello-job.png)

![Report job](evidence/github-actions/03-report-job.png)

A non-blocking `Buffer()` deprecation warning remained in the download logs.

Workflow execution: https://github.com/henriquePonte/LES-DevSecOps/actions/runs/47507575735