# Run against synthetic identifiers only.
source("pilot.R", encoding = "UTF-8")
for (index in seq_len(240)) {
  code <- sprintf("SWP%03d", index)
  owner <- ceiling(index / 80)
  exam <- identify_exam(code, owner)
  stopifnot(exam$id_paciente == ceiling(index / 4),
            exam$tipo_evaluacion == c(1:4)[(index - 1) %% 4 + 1])
  for (other in setdiff(1:3, owner)) stopifnot(is.null(identify_exam(code, other)))
}

# Verify boundary cases and missingness semantics.
for (code in c("", "SWP000", "SWP241", "SWP01", "123")) {
  stopifnot(is.null(identify_exam(code, 1)))
}
# Check the independent views, skipped details and derived endpoints.
stopifnot(sum(spec$type == "calc") == 7, !any(spec$key[spec$type == "calc"] %in% manual),
          !valid_answer("999", "vi_ddiast"), valid_answer("NE", "vi_ddiast"),
          !valid_answer("0", "vpel_visible"), !valid_answer("4", "fevi_visual_vpel"),
          valid_answer("4", "fevi_visual_global"))
sample_values <- setNames(as.list(rep("1", length(manual))), manual)
sample_values$vi_ddiast <- "50"
sample_values$vi_dsist <- "30"
sample_values$septum_vi_diast <- sample_values$pp_vi_diast <- "10"
sample_values$vci_esp <- "20"
sample_values$vci_ins <- "10"
out <- encode_answers(sample_values)
stopifnot(abs(out$vi_masa_estimada - 181.976) < 1e-7,
          abs(out$gpr - 0.4) < 1e-7,
          abs(out$fevi_teicholz - 70.4) < 1e-7,
          out$fevi_teicholz_mayor_50 == 1,
          out$vci_colresp == 50, out$vci_colresp_mayor_50 == 2,
          above_half(50) == 2, above_half(50.01) == 1)
# Verify every skip branch and discard stale measurements after a changed answer.
stopifnot(is.na(out$masa_vi_index), !any(c("edad", "sexo", "imc", "has", "dm",
          "tiempo_min", "asc") %in% spec$key))
hidden <- sample_values
hidden[grep("_visible$", names(hidden))] <- "2"
stopifnot(length(applicable(hidden)) == 6, encode_answers(hidden)$fevi_visual_global == 4,
          is.na(encode_answers(hidden)$vi_masa_estimada), is.na(encode_answers(hidden)$vci_colresp))
one <- sample_values
one$vpel_va_visible <- one$vpel_vm_visible <- "2"
stopifnot(is.na(encode_answers(one)$vpel_va_regurgitacion),
          is.na(encode_answers(one)$vpel_vm_reumatica), encode_answers(one)$base_vm_regurgitacion == 1)
one$papilar_visible <- "2"
stopifnot(encode_answers(one)$fevi_visual_global == 3, is.na(encode_answers(one)$papilar_region))
# Use an asymmetric example to distinguish collapse from the remaining fraction.
breath <- sample_values
breath$vci_ins <- "8"
stopifnot(encode_answers(breath)$vci_colresp == 60,
          encode_answers(breath)$vci_colresp_mayor_50 == 1)
breath$vci_esp <- "0"
stopifnot(is.na(encode_answers(breath)$vci_colresp),
          is.na(encode_answers(breath)$vci_colresp_mayor_50))
for (view in c("vpel", "base", "papilar", "apical")) {
  for (answer in c("2", "3", "4")) {
    changed <- sample_values
    changed[[paste0(view, "_derrame")]] <- answer
    result <- encode_answers(changed)
    stopifnot(is.na(result[[paste0(view, "_region")]]),
              is.na(result[[paste0(view, "_cantidad")]]))
  }
}
missing <- sample_values
missing$vi_ddiast <- missing$vci_esp <- "NE"
out <- encode_answers(missing)
stopifnot(out$vi_ddiast == 999, all(is.na(unlist(out[spec$key[spec$type == "calc"]]))))
message("Assignment and coding tests passed.")
# Exercise the actual R Markdown chunks with temporary synthetic storage.
library(shiny)
script <- tempfile(fileext = ".R")
knitr::purl("pocus_app.Rmd", output = script, quiet = TRUE)
lines <- readLines(script, encoding = "UTF-8")
sandbox <- tempfile()
# Isolate tests from all live accounts and data.
test_accounts <- setNames(vapply(1:4, function(i) bcrypt::hashpw(paste0("test", i), bcrypt::gensalt(4)),
                                character(1)), c(paste0("evaluador", 1:3), "administrador"))
lines[startsWith(lines, "accounts <-")] <- "accounts <- test_accounts"
lines[startsWith(lines, "if (file.exists")] <- "if (FALSE) {"
lines[startsWith(lines, "  if (Sys.getenv")] <- "  if (FALSE) {"
lines[startsWith(lines, "root <-")] <- "root <- sandbox"
server <- function(input, output, session) {
  eval(parse(text = lines), envir = environment())
}
testServer(server, {
  session$setInputs(username = "evaluador1", password = "test1", login = 1)
  stopifnot(!is_admin(), inherits(try(require_admin(), silent = TRUE), "try-error"))
  session$setInputs(first_name = "Ana", last_name = "Prueba", reader = "3", enter = 1)
  stopifnot(owner() == 1)
  session$setInputs(code = "SWP004", open = 1)
  stopifnot(!is.null(output$screen), active()$exam$id_archivo == "SWP004")
  session$setInputs(q0_vi_ddiast = 55, q0_vpel_visible = "1")
})
testServer(server, {
  session$setInputs(username = "evaluador1", password = "test1", login = 1)
  stopifnot(!is_admin(), inherits(try(require_admin(), silent = TRUE), "try-error"))
  session$setInputs(first_name = "Ana", last_name = "Prueba", reader = "3", enter = 1)
  stopifnot(active()$saved$vi_ddiast == "55")
  values <- lapply(exam_questions(active()$exam), function(x) "1")
  names(values) <- paste0("q0_", names(values))
  do.call(session$setInputs, values)
  session$setInputs(check = 1)
  stopifnot(length(review()) == length(manual), grepl("min", output$timer), active()$exam$nombre_evaluador == "Ana Prueba")
  # Verify both review subheadings before submission.
  stopifnot(sum(grepl("<h5>", vapply(lapply(unique(spec[names(review()), "section"]), review_heading), as.character, character(1)), fixed = TRUE)) == 2)
  session$setInputs(submit = 1)
  stopifnot(is.null(active()), length(completed()) == 1)
})
testServer(server, {
  session$setInputs(username = "evaluador1", password = "test1", login = 1)
  stopifnot(!is_admin(), inherits(try(require_admin(), silent = TRUE), "try-error"))
  session$setInputs(first_name = "Ana", last_name = "Prueba", reader = "3", enter = 1)
  session$setInputs(code = "SWP004", open = 1)
  stopifnot(is.null(active()), identical(completed(), "SWP004"))
  session$setInputs(request_code = "SWP004", request = 1)
  stopifnot(path_for("correction_SWP004") %in% storage$files())
})
# Reject credentials in personal name fields and never echo names in the header.
testServer(server, {
  session$setInputs(username = "evaluador1", password = "test1", login = 1)
  session$setInputs(first_name = "evaluador1", last_name = "test1", enter = 1)
  stopifnot(is.null(owner()), is.null(reader_name()))
  session$setInputs(first_name = "Nombre", last_name = "test1", enter = 2)
  stopifnot(is.null(owner()))
  session$setInputs(first_name = "Ana", last_name = "Prueba", enter = 3)
  session$setInputs(code = "SWP003", open = 1)
  stopifnot(!grepl("Ana Prueba", output$screen$html),
            grepl("Ventana paraesternal eje largo", output$screen$html))
})
# Check rejection, role separation and real-time status for the administrator.
testServer(server, {
  session$setInputs(username = "administrador", password = "invalid", login = 1)
  stopifnot(is.null(account()), is.null(owner()), !is_admin())
})
testServer(server, {
  session$setInputs(username = "administrador", password = "test4", login = 1)
  session$setInputs(filter_owner = "0", filter_state = "Todos", filter_code = "")
  stopifnot(is_admin(), is.null(owner()), nrow(status_data()) == 240,
            sum(status_data()$correction) == 1, sum(status_data()$state == "Enviada") == 1)
  session$setInputs(selected_study = "SWP004")
  stopifnot(!is.null(output$record_panel_body), !is.null(output$study_list), !is.null(output$summary_panel))
  storage$write("2_draft_account.json", list(exam = identify_exam("SWP081", 2)))
  session$elapse(10100)
  stopifnot(status_data()$state[81] == "Borrador")
})
# Ensure a duplicate never changes the initial submitted record.
source("storage.R")
store <- local_store(sandbox)
stopifnot(!store$write("1_SWP004.json", list(test = TRUE), replace = FALSE),
          store$read("1_SWP004.json")$nombre_evaluador == "Ana Prueba")
message("Synthetic Shiny workflow passed.")

# Simulate the Dropbox endpoints without a network connection or real secrets.
responses <- list(
  list(200, '{"access_token":"test","expires_in":14400}'),
  list(200, '{"entries":[{"name":"1_SWP001.json"}],"has_more":true,"cursor":"test"}'),
  list(200, '{"entries":[],"has_more":false}'),
  list(200, '{"name":"1_SWP001.json"}'),
  list(409, '{"error_summary":"path/conflict/file/"}'),
  list(200, '{"name":"Médico"}'),
  list(409, '{"error_summary":"path/not_found/"}'),
  list(200, '{}'),
  list(503, '{}')
)
mock_request <- function(request) {
  result <- responses[[1]]
  responses <<- responses[-1]
  httr2::response(status_code = result[[1]], headers = list("content-type" = "application/json"),
                  body = charToRaw(result[[2]]))
}
remote <- dropbox_store(list(key = "test", refresh = "test"), mock_request)
key <- "1_SWP001.json"
stopifnot(identical(remote$files(), key),
          remote$write(key, list(x = 1), FALSE),
          !remote$write(key, list(x = 2), FALSE),
          remote$read(key)$name == "Médico",
          is.null(remote$read(key)))
invisible(remote$remove(key))
stopifnot(inherits(try(remote$files(), silent = TRUE), "try-error"),
          !length(responses))
message("Simulated Dropbox API tests passed.")
# Round-trip two synthetic modalities and verify exclusions, types and labels.
source("excel.R", encoding = "UTF-8")
pocus <- store$read("1_SWP004.json")
pocus$id_archivo <- "SWP001"
pocus$tipo_evaluacion <- 1
pocus$vd_diast <- 999
pocus$apical_region <- NULL
pocus$nombre_evaluador <- "María Prueba"
pocus$nombres_evaluador <- pocus$apellidos_evaluador <- NULL
stopifnot(store$write("1_SWP001.json", pocus), store$write("1_draft_test.json", list(exam = pocus)))
workbook <- tempfile(fileext = ".xlsx")
export_workbook(store, workbook)
table_data <- readxl::read_excel(workbook)
dictionary <- readxl::read_excel(workbook, sheet = "Diccionario")
stopifnot(nrow(table_data) == 2, identical(table_data$id_archivo, c("SWP001", "SWP004")),
          table_data$vd_diast[1] == 999, table_data$fevi_teicholz[2] == 0,
          table_data$nombre_evaluador[1] == "María Prueba",
          is.na(table_data$nombres_evaluador[1]), table_data$nombres_evaluador[2] == "Ana",
          table_data$apellidos_evaluador[2] == "Prueba", table_data$id_evaluador[2] == 1,
          table_data$etiqueta_evaluador[2] == "Evaluador 1",
          !anyNA(table_data$fecha_guardado_utc),
          setequal(names(table_data), dictionary$variable))
message("Excel round-trip passed.")
export_workbook(local_store(tempfile()), workbook)
stopifnot(nrow(readxl::read_excel(workbook)) == 0)
message("Empty workbook passed.")

# Use isolated storage for every reset test, including backup and permission failures.
testServer(server, {
  session$setInputs(username = "evaluador1", password = "test1", login = 1)
  session$setInputs(selected_study = "SWP004", reset_study = 1, reset_all = 1)
  session$setInputs(confirm_id = "RESTABLECER TODO", confirm_reset = 1)
  stopifnot(is.null(pending_reset()), "1_SWP004.json" %in% storage$files())
})
testServer(server, {
  session$setInputs(username = "administrador", password = "test4", login = 1)
  session$setInputs(selected_study = "SWP004", reset_study = 1)
  session$setInputs(confirm_id = "SWP005", confirm_reset = 1)
  stopifnot("1_SWP004.json" %in% storage$files())
  session$setInputs(confirm_id = "SWP004", confirm_reset = 2)
  stopifnot(nrow(status_data()) == 240, status_data()$state[4] == "Pendiente", !status_data()$correction[4],
            status_data()$state[1] == "Enviada", status_data()$state[81] == "Borrador")
  backups <- grep("[.]xlsx$", storage$files(), value = TRUE)
  stopifnot(length(backups) == 1, nrow(readxl::read_excel(file.path(sandbox, backups))) == 2)
})
# The original account can now re-open the same ID from a blank form.
testServer(server, {
  session$setInputs(username = "evaluador1", password = "test1", login = 1)
  session$setInputs(first_name = "Ana", last_name = "Prueba", enter = 1)
  session$setInputs(code = "SWP004", open = 1)
  stopifnot(active()$exam$id_archivo == "SWP004", !length(active()$saved), active()$seconds == 0)
})
# A failed verification cannot trigger any deletion.
failed <- store
failed$backup <- function(key, bytes) FALSE
original <- store$files()
stopifnot(inherits(try(reset_records(failed, list(global = TRUE, code = "RESTABLECER TODO")),
                       silent = TRUE), "try-error"), identical(store$files(), original))
testServer(server, {
  session$setInputs(username = "administrador", password = "test4", login = 1)
  session$setInputs(reset_all = 1)
  session$setInputs(cancel_reset = 1)
  stopifnot(is.null(pending_reset()), identical(storage$files(), original))
  session$setInputs(reset_all = 2)
  session$setInputs(confirm_id = "RESTABLECER TODO", confirm_reset = 1)
  stopifnot(all(status_data()$state == "Pendiente"), !length(active_keys(storage$files())),
            length(grep("[.]xlsx$", storage$files())) == 2)
})
message("Reset, backup, re-evaluation and authorization tests passed.")
