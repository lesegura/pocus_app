# Map a manually entered file to its assigned evaluator and patient.
identify_exam <- function(code, evaluator) {
  code <- toupper(trimws(code))
  if (!grepl("^SWP[0-9]{3}$", code)) return(NULL)
  index <- as.integer(substring(code, 4))
  if (!index %in% seq_len(240) || (index - 1) %/% 80 + 1 != evaluator) return(NULL)

  # Keep linkage fields on the server.
  list(id_archivo = code, id_paciente = (index - 1) %/% 4 + 1,
       tipo_evaluacion = (index - 1) %% 4 + 1,
       id_evaluador = evaluator, nombre_evaluador = paste("Evaluador", evaluator))
}

# Define labels and database codes once for the form and review screen.
yes_no <- c("No" = 0, "Sí" = 1)
questions <- list(
  edad = list("Edad (años)"),
  sexo = list("Sexo", c("Femenino" = 0, "Masculino" = 1)),
  imc = list("IMC (kg/m²)"),
  has = list("Hipertensión arterial", yes_no),
  dm = list("Diabetes mellitus", yes_no),
  tiempo_min = list("Duración del estudio (min)"),
  plax_adecuada = list("Vista PLAX adecuada", yes_no),
  psax_adecuada = list("Vista PSAX adecuada", yes_no),
  calidad_global = list("Calidad global", c("No diagnóstica" = 1, "Subóptima" = 2, "Adecuada" = 3)),
  ddvi = list("DDVI (mm)"),
  dsvi = list("DSVI (mm)"),
  septum = list("Septum (mm)"),
  pared_posterior = list("Pared posterior (mm)"),
  ai = list("AI (mm)"),
  raiz_aortica = list("Raíz aórtica (mm)"),
  fevi_visual = list("FEVI visual", c("Reducida (<50%)" = 0, "Conservada (≥50%)" = 1)),
  derrame = list("Derrame pericárdico", yes_no)
)

# Omit acquisition time entirely for transthoracic studies.
exam_questions <- function(exam) {
  if (exam$tipo_evaluacion == 4) questions[names(questions) != "tiempo_min"] else questions
}

# Distinguish unavailable measurements from missing answers.
can_skip <- function(key) key %in% c("ddvi", "dsvi", "septum", "pared_posterior",
                                    "ai", "raiz_aortica", "fevi_visual", "derrame")

# Validate numeric input and coded answers on the server.
valid_answer <- function(value, key) {
  if (length(value) != 1 || is.na(value)) return(FALSE)
  if (identical(value, "NE")) return(can_skip(key))
  question <- questions[[key]]
  if (length(question) == 2) return(value %in% question[[2]])
  is.finite(suppressWarnings(as.numeric(value))) && as.numeric(value) >= 0
}

# Convert explicit unavailable answers to numeric missing values plus flags.
encode_answers <- function(answers) {
  fields <- purrr::imap(answers, function(value, key) {
    stopifnot(valid_answer(value, key))
    missing <- identical(value, "NE")
    result <- setNames(list(if (missing) NA_real_ else as.numeric(value)), key)
    if (can_skip(key)) result[[paste0(key, "_no_evaluable")]] <- as.integer(missing)
    result
  })
  do.call(c, unname(fields))
}
