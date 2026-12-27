# Evaluación ecocardiográfica

Este repositorio contiene el código de una aplicación desarrollada en R Shiny para que tres cardiólogos registren de forma estandarizada los hallazgos de 240 ecocardiogramas de 60 pacientes. El objetivo del estudio piloto es evaluar la precisión diagnóstica de la ecocardiografía portátil (POCUS) tomando como referencia el ecocardiograma transtorácico de cada paciente.

[Open the pilot](https://luisepisegura.shinyapps.io/pocus-app-demo/).

## Access

Four individual accounts use bcrypt verification. Guest login is disabled.
Evaluador 1 covers SWP001–080, Evaluador 2 SWP081–160 and Evaluador 3 SWP161–240.
The server binds accounts to assignments. Each reader provides a name for
attribution, resumes one account-specific draft and can request a correction.
After submission, only the administrator can view records or export the workbook.
Use one device per reader and sign out when finished.

The administrator sees all 240 slots, status counts, patient completion,
correction requests, filters and individual submitted records. Status refreshes
every ten seconds while the panel is open. Historical guest drafts stay separate.
The hosted app uses the POCUS_pilot Dropbox application folder. Local sessions
use ../pocus_data. Keep credentials, clinical material and exports out of Git.
Use synthetic records until the clinical deployment has been reviewed.

## Deployment

Run Rscript test_pilot.R with Pandoc available. Install bcrypt alongside the
existing dependencies. For deployment stage only pocus_app.Rmd, pilot.R,
admin.R, storage.R, excel.R, codebook.tsv and the two private server files
accounts.rds and private_config.rds in a private temporary directory. The
server files live under PocusPilot in local Windows application data.
Never bundle the individual password handoff files. Never place server files
under www. Protect administrative access to deployment bundles.
Deploy to pocus-app-demo (18671368) with pocus_app.Rmd as primary document.
The app fails closed without the account verifiers. To rotate a credential,
replace its bcrypt verifier offline, redeploy and recheck all roles.

## Echocardiography codebook

The 77 study columns include 70 manual fields, six computed fields and one
reserved index. Join ASC after evaluation using the validated patient linkage.
Calculate masa_vi_index as vi_masa_estimada in grams divided by positive ASC in
square meters. Age, sex, BMI, HAS, DM and acquisition duration are external.
The interpretation timer remains in minutes.

A hidden measurement is blank. An explicitly unavailable measurement is 999.
Calculations exclude 999 and propagate missing inputs. Convert millimeters to
centimeters before computing mass and Teicholz volumes. VCI collapse is 100
times the difference between expiration and inspiration divided by expiration.
Both thresholds use strictly greater than 50 percent before rounding.
Visibility code 2 hides the associated branch. Global visual FEVI uses code 3
if one required view is absent and 4 if both are absent. Grade 3 image quality
alone does not imply invisibility. The administrator's Excel download includes calculations.

## Administrator resets

Select a submitted or draft ID to reset that study, or choose Restablecer toda
la base for all studies. Both actions require explicit typed confirmation.
A dated base_ecocardio_YYYYMMDD.xlsx file (UTC, numbered on repeat) is written
and verified in the storage root before removing active records. The Respaldo
sheet includes serialized data for submissions, drafts and correction requests.
Backups are sensitive and are excluded from normal exports. Accounts and
assignments remain unchanged. Ask readers to pause during a reset.
Dropbox removes files individually with revision checks. If interrupted,
check status and the verified backup before retrying. A server crash can leave
restableciendo.json behind. Check for an active reset before clearing that lock.
