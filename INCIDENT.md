# Incident audit: linkwatch (seed 19)

Starting point: `pytest -q` gave 6 failed, 11 passed. After the fixes: 17 passed.

## Fault 1: parse_line reads the device name from the state field

Symptom: `test_parse_line` failed with `'device': 'up'` instead of `'sw-core-01'`. `/summary` listed the down devices as `['down', 'down']` instead of `['sw-acc-03', 'sw-edge-07']`, so `test_summary_of_sample`, `test_summary_with_devices_down` and `test_summary_of_the_shipped_log` failed too.

Cause: A log line is `time device state latency`, so after `split()` the device is `parts[1]`. The code used `parts[2]` for both `device` and `state`, so every record took its state as its device name.

Fix: In `linkwatch.py`, `parse_line` now uses `"device": parts[1]`.

Prevent: Unpack the line into named variables (`time, device, state, latency = line.split()`) instead of using index numbers. A wrong position is then easy to spot, and a line with the wrong number of fields fails loudly.

## Fault 2: mgmt_port multiplies the seed by 100

Symptom: `test_port_of_device_3` failed: `assert 10903 == 9193`.

Cause: The docstring and the test say the port is `9000 + SEED * 10 + index`, which is 9000 + 190 + 3 = 9193 for seed 19. The code multiplied by 100 (9000 + 1900 + 3 = 10903), so every device got a port 1710 too high.

Fix: In `linkwatch.py`, `mgmt_port` now returns `9000 + SEED * 10 + index`.

Prevent: Make the CI `test` job a required status check on `main`, so a commit with a failing test like this one cannot be merged.

## Fault 3: unknown paths answer 200 instead of 404

Symptom: `test_unknown_path` failed: `assert 200 == 404`. A request to `/nothing-here` got a "success" code with a `{"error": "not found"}` body.

Cause: The last `return` in `server.handle` sent status 200 for every path that is not `/health` or `/summary`. Clients and monitoring tools trust the status code, so a missing page looked like a working one.

Fix: In `server.py`, the fallback now returns `404, json.dumps({"error": "not found"})`.

Prevent: Use the named constants from `http.HTTPStatus` (for example `HTTPStatus.NOT_FOUND`) so that the code says what it means and a wrong number stands out in review.

## Fault 4: the Dockerfile does not copy the log file into the image

Symptom: Found when reading the Dockerfile and compose file together. Only `linkwatch.py` and `server.py` are copied into `/app`, but compose sets `DATA_FILE=/app/data/links.log`. `Handler.do_GET` opens that file before it looks at the path, so every request, `/health` included, raises `FileNotFoundError` and the client gets no answer.

Cause: The `COPY` line for the `data/` folder is missing, so the container has no log file to read.

Fix: In `Dockerfile`, added `COPY data/ ./data/` after the line that copies the Python files.

Prevent: Add a smoke test to CI that starts the built container and runs `curl --fail` against `/health` and `/summary`, so an image that builds but cannot serve is caught.

## Fault 5: compose builds from a folder that does not exist

Symptom: Found when reading `compose.yaml`. `docker compose build` would stop with an error like `unable to prepare context: path "./app" not found`, because the repository has no `app/` folder. The Dockerfile and the code are at the top level.

Cause: The build `context` was set to `./app`. Docker looks for the Dockerfile and the files to `COPY` in that folder.

Fix: In `compose.yaml`, set `context: .` so the build uses the repository root, where the `Dockerfile` is.

Prevent: Run `docker compose config` and `docker compose build` in the CI pipeline, so a broken compose file fails the build instead of failing on someone's machine at deploy time.

## Fault 6: Jenkins runs pytest outside the virtual environment

Symptom: Found when reading the `Jenkinsfile`. The Test stage would fail with `pytest: not found` (exit code 127), or would run a different pytest than the one the pipeline installed.

Cause: The Install stage installs pytest into `.venv` with `.venv/bin/pip`, but the venv is never activated, and each `sh` step starts a new shell anyway. The Test stage then called plain `pytest`, which is not on the agent's `PATH`.

Fix: In `Jenkinsfile`, the Test stage now runs `.venv/bin/pytest -q`.

Prevent: Always call tools by their path inside the venv (`.venv/bin/...`) in every `sh` step, and run the Jenkinsfile on a clean agent that has no pytest installed globally, so this kind of mistake shows up at once.

## Fault 7: the CI workflow runs an image tag that was never built

Symptom: Found when reading `ci.yml`. The `package` job builds `bytown-linkwatch:seed-$SEED`, but the "Run the image" step runs `bytown-linkwatch:latest`. On GitHub Actions this fails with `Unable to find image 'bytown-linkwatch:latest' locally` followed by `pull access denied`.

Cause: The image was tagged only as `seed-19`. No `latest` tag exists locally, so Docker tries to pull it from Docker Hub, where it does not exist.

Fix: In `.github/workflows/ci.yml`, the run step now uses `bytown-linkwatch:seed-$SEED`, the same tag the build step creates.

Prevent: Define the full image name once (for example `IMAGE: bytown-linkwatch:seed-19` in `env`) and use `$IMAGE` in both the build and the run steps, so the two can never drift apart.

## Fault 8: the playbook names a template file that does not exist

Symptom: Found when reading `ansible/site.yml`. The task "Write the settings file from a template" uses `src: bytown.env.j2`, but the file in `ansible/templates/` is `linkwatch.env.j2`. The play would stop with `Could not find or access 'bytown.env.j2'`, before the start and health-check tasks run.

Cause: A wrong file name. The template module looks in `templates/` for exactly the name given in `src`.

Fix: In `ansible/site.yml`, changed `src` to `linkwatch.env.j2`.

Prevent: Run the playbook in check mode (`ansible-playbook site.yml --check`) against a test container in CI. Unlike `--syntax-check`, a check-mode run looks for the template file, so a missing file is caught before a real deploy.

## Optional

R1 (bytown.cfg): The `HTTP` service used `host_name bytown-web`, but the only host defined is `bytown-web-19`. Nagios refuses to start when a service points to an undefined host.
Fix: changed the service's `host_name` to `bytown-web-19` so it matches the `define host` block.

R2 (events.ndjson): The document for event id 9 (line 20) used single quotes, which is not valid JSON, so Elasticsearch could not parse it and that event (a 500) was not indexed, leaving the error counts short by one.
Fix: rewrote line 20 with double quotes: `{"id": 9, "path": "/api/alerts", "status": 500, "bytes": 703}`.
