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
  stopifnot(file.exists(path_for("correction_SWP004")))
})
message("Synthetic Shiny workflow passed.")
