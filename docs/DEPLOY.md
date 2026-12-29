# Deploying to Render

One free web service and one free Postgres, described in `render.yaml`. Solid Queue runs as
threads inside Puma, so there is no separate worker service.

Render's menu and button names below may differ slightly: they could not be checked against the
live dashboard when this was written.

## Before you start

1. Merge the work into `main` and confirm CI is green on GitHub (**Actions** tab). Render is set
   to deploy only commits whose checks pass.
2. Get a **master key**. `config/master.key` is deliberately not in git. Either copy the one from
   the machine where the app was generated, or make your own pair:

       rm config/credentials.yml.enc
       EDITOR="nano" bin/rails credentials:edit   # save and close without changes
       git add config/credentials.yml.enc && git commit -m "Regenerate credentials" && git push
       cat config/master.key                      # keep this; put it in a password manager

3. Choose a **demo password** (8 characters or more).

## Create the services

1. Sign up or log in at https://dashboard.render.com using **GitHub**.
2. Click **New** (top right), then **Blueprint**.
3. Connect the `Aliankhann/PennyRound` repository. Grant Render access to it if GitHub asks.
4. Give the blueprint a name, choose the branch `main`, and leave the path as `render.yaml`.
5. Render lists one web service (`pennyround`) and one database (`pennyround-db`) and asks for
   the two secret values:
   - `RAILS_MASTER_KEY`: the key from step 2 above.
   - `DEMO_PASSWORD`: your demo password.
6. Click **Deploy Blueprint** (or **Apply**). Wait for both to finish.

## Check it works

1. Open the web service. Its URL is at the top, like `https://pennyround.onrender.com`
   (Render may add a suffix).
2. Visit `<URL>/up`. It should be a plain green page.
3. In **Logs**, look for `Seeds: created demo account ...` and `SolidQueue-... Started Worker`.
4. Log in as `demo@pennyround.example` with your demo password.
5. Add a $4.35 purchase, press "Close week now", and confirm $5.30 is invested. The button does not
   use the background worker, so also check the logs for `WeeklyCloseJob` after the next full hour.
6. Put the URL in `README.md`.

## Free plan limits (checked December 2026; re-check before relying on them)

- The web service sleeps after 15 minutes without traffic and takes about a minute to wake.
  Background jobs do not run while it sleeps. Open the site a few minutes before anyone reviews it.
- The free database **expires 30 days after creation**. There is a 14-day grace period to
  upgrade, after which the data is deleted. It has no backups. Only one free database is allowed
  per workspace.
- No shell, one-off jobs or pre-deploy command on free web services. That is why
  `bin/render-build.sh` prepares and seeds the database during the build.
- 750 free instance hours per workspace per month.
- To stay awake and keep data, upgrade both in the dashboard (check current prices). Then also
  change the `plan:` lines in `render.yaml`, or a blueprint sync will set them back to free.

Sources: [free instances](https://render.com/docs/free),
[blueprint reference](https://render.com/docs/blueprint-spec). These were read through search
summaries only, not opened directly.

## Changing things later

- Secrets: web service, **Environment**. Changing `DEMO_PASSWORD` does **not** change an account
  that already exists.
- Reset the demo (for example before recording a video): change `DEMO_EMAIL` in `render.yaml`
  and push. The next deploy seeds a fresh account and leaves the old one untouched. Nothing is
  deleted.
- Do not publish the demo password unless you are happy for visitors to change that account.

## If the deploy fails

| Symptom | Likely cause |
|---|---|
| `Missing secret_key_base` or a decryption error | `RAILS_MASTER_KEY` is missing or does not match `config/credentials.yml.enc` |
| Blueprint cannot create the database | The workspace already has a free database |
| `Seeds: DEMO_PASSWORD not set` | Add it under **Environment**, then redeploy |
| Push does not deploy | CI failed or did not run |
| Service restarts with out-of-memory | Check `SOLID_QUEUE_SUPERVISOR_MODE=async` and `WEB_CONCURRENCY=0` |
