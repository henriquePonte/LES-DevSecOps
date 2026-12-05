# Tutorial 10 – DevSecOps Pipeline

**Software Engineering Laboratory (LES2026)**

## Exercise 1 – Plan and Protect

### Introduction

In Exercise 1 you carry out the first security activities of the software life cycle: **model the threats** to a container-based pipeline and **protect the developer workstation**. In Exercise 2 (next week) you automate security scanning.

### Objectives and learning outcomes

- Understand the DevOps philosophy, the secure pipeline and the shift-left principle.
- Build a threat model with trust boundaries and rate its threats.
- Identify and mitigate risks in a container-focused CI/CD pipeline.
- Install a client-side secret-scanning control and discuss its limits.
- Create a first GitHub Actions workflow.

### Requirements

Git, Docker (with Compose), a code editor (e.g. VS Code), OWASP Juice Shop, OWASP Threat Dragon, a GitHub account.

### Phase 1 – Environment, repository and baseline application

1. Install Git, Docker and a code editor.
2. Clone Juice Shop: `git clone https://github.com/juice-shop/juice-shop.git`
3. **Create your own repository.** On GitHub create a new empty repository (e.g. `secdevops-lab`). In the cloned folder, replace the remote and push:

   ```bash
   git remote set-url origin https://github.com/YOUR_USERNAME/secdevops-lab.git
   git push -u origin main
   ```

   Use `main` or `master`, whichever your clone uses (`git branch --show-current`).

4. **Analyze the structure.** Fill a table of at least eight top-level folders/files and their role (for example `Dockerfile`, `package.json`, `data/`, `frontend/`, `routes/`). Discuss with a colleague.
5. **Run the application.** Create `docker-compose.yml` from `docker-compose.example.yml` (or the example below):

   ```yaml
   services:
     juice-shop:
       image: bkimminich/juice-shop:latest
       container_name: juice_shop
       ports:
         - "127.0.0.1:3000:3000"
       restart: unless-stopped
   ```

   ```bash
   docker compose -f docker-compose.yml up -d
   ```

   Open `http://localhost:3000`. Binding to `127.0.0.1` keeps this intentionally vulnerable application off your network.

6. **Reflection (3 lines):** why do we bind to localhost?

### Phase 2 – Practical threat modeling with OWASP Threat Dragon

Goals: apply threat-modeling concepts and produce a tangible artefact that identifies and ranks risks in the planned pipeline.

1. **Run Threat Dragon** (web version, desktop app, or Docker). For Docker, create `config.env` in a folder `threat-dragon`, generate **each** secret with `openssl rand -hex 16`, and never commit this file:

   ```env
   ENCRYPTION_KEYS='[{"isPrimary": true, "id": 0, "value": "<generated 32 hex chars>"}]'
   ENCRYPTION_JWT_SIGNING_KEY=<generated>
   ENCRYPTION_JWT_REFRESH_SIGNING_KEY=<generated>
   NODE_ENV=development
   SERVER_API_PROTOCOL=http
   ```

   Replace the value of the keys using this command (run the command for each key that you need to create):

   ```bash
   openssl rand -hex <16/32>
   ```

   ```bash
   docker run --name threat-dragon -d -it --rm -p 8080:3000 \
     -v "$(pwd)/config.env:/app/.env" owasp/threat-dragon:stable
   ```

2. **Create a new Threat Model.** Start a new project and give it a descriptive name, such as "Juice Shop Secure Pipeline".
3. Draw a Data Flow Diagram (DFD). A Data Flow Diagram illustrates:
   1. Who interacts with your application.
   2. Which systems and components process data.
   3. Where data is stored.
   4. How information travels between components.

   Threat Dragon provides several types of diagram elements.

   ![Threat Dragon diagram elements](images/exercise-01/dfd-elements.png)

   | Element | Description |
   | --- | --- |
   | External Entity | Any entity controlled by the system or application |
   | Process | Command executables, libraries, services, endpoints |
   | Data Store | Databases, files, queues, any data processed |
   | Data Flow | Any communication, traffic, call, etc. between entities or process |
   | Trust Boundary | Where trust levels change. Identifying the software's trust boundaries will help you focus on analyzing the areas of greater concern. |

4. Create a simple diagram that models the planned workflow. I suggest starting with this simple architecture.

   ![STRIDE Threat Modelling example architecture](images/exercise-01/stride-threat-modelling.jpg)

   Your diagram should at least contain these components:

   | Component | Type | Name |
   | --- | --- | --- |
   | 1 | External Entity | Customer / User |
   | 2 | Process | Web Browser |
   | 3 | Process | Juice Shop Application |
   | 4 | Data Store | Juice Shop Database |
   | 5 | Trust Boundary | Docker Container Boundary |

   And these data flows:

   1. User → Browser: User requests.
   2. Browser → Juice Shop: HTTP requests.
   3. Juice Shop → Browser: HTTP responses.
   4. Juice Shop → Database: Read/write operations.
   5. Database → Juice Shop: Retrieved data.

   Here is an example of diagram in Threat Dragon:

   ![Example diagram in Threat Dragon](images/exercise-01/threat-dragon-example.jpg)

5. **Identify and Document Threats.** Using the diagram and guided by the OWASP Top 10 Security Risks[^1], identify and add at least six threats to the model. For each threat, specify the component it affects and provide a description. For Juice Shop, examples are:

   | Component | Possible threat |
   | --- | --- |
   | User | Account impersonation |
   | Browser | Cross-site scripting (XSS) |
   | HTTP communication | Interception or tampering |
   | Juice Shop | SQL injection |
   | Database | Unauthorized data access |

   You can use the STRIDE threat model:

   - **S** – Spoofing
   - **T** – Tampering
   - **R** – Repudiation
   - **I** – Information Disclosure
   - **D** – Denial of Service
   - **E** – Elevation of Privilege

6. **Propose Mitigations.** For each identified threat, propose a corresponding mitigation. You may use a public Large Language Model (LLM) to help identify suitable mitigation strategies.
7. Rank the three threats you consider most urgent and justify their order using: **Risk = Likelihood × Impact.** Use an LLM to do the ranking based on likelihood and impact and compare your ranking with the LLM's ranking.
8. Export the model (JSON) and the diagram (image). You can save or export your OWASP Threat Dragon model as a **JSON file**. The steps depend on whether you're using the desktop or web version.

   **Option 1: Threat Dragon Desktop (Mac)**

   1. Open your Juice Shop threat model.
   2. Click **File** in the top menu.
   3. Select **Save** or **Save As**, depending on whether you've already saved it.
   4. Choose a folder on your Mac, such as Documents.
   5. Give the file a name, for example: `JuiceShop_Threat_Model.json`
   6. Save the file.

   **Option 2: Threat Dragon Web Version**

   The web version stores models in a configured repository or local storage, depending on how it is set up. For example: `secdevops-lab/ThreatDragonModels/Juice Shop Secure Pipeline`

### Phase 3 – Pre-commit secret scanning (shift left)

Goal: implement a client-side preventative control at the earliest point, the developer's machine.

1. Install the framework: `sudo apt install pre-commit` (or `pip install pre-commit`).
2. Configure Gitleaks. Gitleaks[^2] is an open-source tool that scans Git repositories for hardcoded secrets and sensitive data. In the root of the repository create `.pre-commit-config.yaml` using the **official hook** (note the list dashes and indentation):

   ```yaml
   repos:
     - repo: https://github.com/gitleaks/gitleaks
       rev: v8.28.0
       hooks:
         - id: gitleaks
   ```

3. Install the hook: `pre-commit install`. Explain every key (`repos`, `repo`, `rev`, `hooks`, `id`) and why `rev` is pinned.
4. Test the Secret Scanning Hook. Stage the modified file:

   ```bash
   git add .pre-commit-config.yaml
   ```

   Attempt to commit the change:

   ```bash
   git commit -m "feat: Testing gitleaks functionalities"
   ```

5. **Test with a fake secret.** Create `test-secret.txt` containing a made-up credential in a typical format (never a real one, example: `AWS_ACCESS_KEY_ID = "AKIAQWERTYUIOPASDFGH"`), then:

   ```bash
   git add test-secret.txt
   git commit -m "test: fake secret"
   ```

   Observe and screenshot the blocked commit; note which rule fired. Gitleaks may ignore well-known documentation keys: if nothing is detected, change the fake value and record that behaviour.

6. Remove the file (`git rm --cached test-secret.txt`, delete it), then commit `.pre-commit-config.yaml` normally.
7. **Discussion question:** name two ways this control can be bypassed or missed (for example `git commit --no-verify`, or a fresh clone where `pre-commit install` was never run) and what second control you would add on the server side.

### Phase 4 – Basic concepts and CI/CD pipeline (Hello, world!)

![GitHub Actions outcome](images/exercise-01/github-actions-outcome.jpg)

*Figure 3. GitHub Actions outcome*

[^1]: <https://top10.owasp.org/2025/>
[^2]: <https://github.com/gitleaks/gitleaks>
