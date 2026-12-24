# Run against synthetic identifiers only.
source("pilot.R", encoding = "UTF-8")
for (index in seq_len(240)) {
  code <- sprintf("SWP%03d", index)
  owner <- ceiling(index / 80)
  exam <- identify_exam(code, owner)
  stopifnot(exam$id_paciente == ceiling(index / 4),
            exam$tipo_evaluacion == c(1:4)[(index - 1) %% 4 + 1],
            ("tiempo_min" %in% names(exam_questions(exam))) == (index %% 4 != 0))
  for (other in setdiff(1:3, owner)) stopifnot(is.null(identify_exam(code, other)))
}

# Verify boundary cases and missingness semantics.
for (code in c("", "SWP000", "SWP241", "SWP01", "123")) {
  stopifnot(is.null(identify_exam(code, 1)))
}
answers <- encode_answers(list(ddvi = "NE", derrame = "0", fevi_visual = "NE"))
stopifnot(is.na(answers$ddvi), answers$ddvi_no_evaluable == 1,
          answers$derrame == 0, answers$derrame_no_evaluable == 0,
          answers$fevi_visual_no_evaluable == 1,
          !valid_answer("", "ddvi"), !valid_answer("-1", "imc"),
          !valid_answer("3", "sexo"), valid_answer("3", "calidad_global"))
message("Assignment and coding tests passed.")
# Exercise the actual R Markdown chunks with temporary synthetic storage.
library(shiny)
script <- tempfile(fileext = ".R")
knitr::purl("pocus_app.Rmd", output = script, quiet = TRUE)
lines <- readLines(script, encoding = "UTF-8")
sandbox <- tempfile()
lines[startsWith(lines, "if (file.exists")] <- "if (FALSE) {"
lines[startsWith(lines, "  if (Sys.getenv")] <- "  if (FALSE) {"
lines[startsWith(lines, "root <-")] <- "root <- sandbox"
server <- function(input, output, session) {
  eval(parse(text = lines), envir = environment())
}
testServer(server, {
  session$setInputs(first_name = "Ana", last_name = "Prueba", reader = "1", enter = 1)
  session$setInputs(code = "SWP004", open = 1)
  stopifnot(!is.null(output$screen), active()$exam$id_archivo == "SWP004")
  session$setInputs(q0_edad = 55)
})
testServer(server, {
  session$setInputs(first_name = "Ana", last_name = "Prueba", reader = "1", enter = 1)
  stopifnot(active()$saved$edad == "55")
  values <- lapply(exam_questions(active()$exam), function(x) "1")
  names(values) <- paste0("q0_", names(values))
  do.call(session$setInputs, values)
  session$setInputs(check = 1)
  stopifnot(length(review()) == 16, grepl("min", output$timer), active()$exam$nombre_evaluador == "Ana Prueba")
  session$setInputs(submit = 1)
  stopifnot(is.null(active()), length(completed()) == 1)
})
testServer(server, {
  session$setInputs(first_name = "Ana", last_name = "Prueba", reader = "1", enter = 1)
  session$setInputs(code = "SWP004", open = 1)
  stopifnot(is.null(active()), identical(completed(), "SWP004"))
  session$setInputs(request_code = "SWP004", request = 1)
  stopifnot(path_for("correction_SWP004") %in% storage$files())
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
pocus$tiempo_min <- 4.25
pocus$ddvi <- NA_real_
pocus$ddvi_no_evaluable <- 1
pocus$nombre_evaluador <- "María Prueba"
stopifnot(store$write("1_SWP001.json", pocus), store$write("1_draft_test.json", pocus))
workbook <- tempfile(fileext = ".xlsx")
export_workbook(store, workbook)
table_data <- readxl::read_excel(workbook)
dictionary <- readxl::read_excel(workbook, sheet = "Diccionario")
stopifnot(nrow(table_data) == 2, identical(table_data$id_archivo, c("SWP001", "SWP004")),
          is.na(table_data$ddvi[1]), table_data$ddvi_no_evaluable[1] == 1,
          table_data$nombre_evaluador[1] == "María Prueba", table_data$tiempo_min[1] == 4.25,
          is.na(table_data$tiempo_min[2]), !anyNA(table_data$fecha_guardado_utc),
          setequal(names(table_data), dictionary$variable))
message("Excel round-trip passed.")
export_workbook(local_store(tempfile()), workbook)
stopifnot(nrow(readxl::read_excel(workbook)) == 0)
message("Empty workbook passed.")
