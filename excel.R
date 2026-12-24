# Build one typed row per submitted exam with stable columns across modalities.
export_row <- function(record) {
  base_keys <- c("id_archivo", "id_paciente", "tipo_evaluacion", "id_evaluador",
                 "nombre_evaluador", "etiqueta_evaluador", "tipo_acceso")
  key <- record$id_archivo
  exam <- identify_exam(key, record$id_evaluador)
  stopifnot(!is.null(exam), exam$id_paciente == record$id_paciente,
            exam$tipo_evaluacion == record$tipo_evaluacion)
  row <- record[base_keys]
  row$evaluacion <- c("POCUS 1", "POCUS 2", "POCUS 3", "Ecocardiograma transtorácico")[exam$tipo_evaluacion]
  numeric_keys <- c(names(questions), paste0(Filter(can_skip, names(questions)), "_no_evaluable"),
                    "tiempo_interpretacion_min")
  for (field in numeric_keys) {
    value <- record[[field]]
    row[[field]] <- if (is.null(value)) NA_real_ else as.numeric(value)
  }
  row$fecha_guardado_utc <- as.POSIXct(record$fecha_guardado, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
  as.data.frame(row, stringsAsFactors = FALSE)
}

# Document the numeric codes and missing data conventions in Spanish.
export_dictionary <- function() {
  labels <- vapply(questions, function(item) item[[1]], character(1))
  coding <- vapply(questions, function(item) {
    if (length(item) == 1) return("Numérica")
    paste(paste(item[[2]], names(item[[2]]), sep = " = "), collapse = " | ")
  }, character(1))
  coding["tiempo_min"] <- "Minutos de adquisición. En blanco para transtorácico."
  extra <- c(id_archivo = "Identificador SWP", id_paciente = "Paciente (1 a 60)",
             tipo_evaluacion = "1–3 = POCUS | 4 = Ecocardiograma transtorácico",
             evaluacion = "Nombre del estudio", id_evaluador = "Evaluador (1 a 3)",
             nombre_evaluador = "Nombre y apellido declarados", etiqueta_evaluador = "Evaluador seleccionado",
             tipo_acceso = "Modalidad de ingreso", tiempo_interpretacion_min = "Minutos de interpretación",
             fecha_guardado_utc = "Fecha y hora de envío en UTC")
  flags <- paste0(Filter(can_skip, names(questions)), "_no_evaluable")
  data.frame(variable = c(names(extra), names(labels), flags),
             descripcion = c(extra, labels, rep("Indicador de medición o hallazgo no evaluable", length(flags))),
             codigo = c(rep("", length(extra)), coding, rep("0 = Evaluado | 1 = No evaluable (valor en blanco)", length(flags))),
             row.names = NULL)
}

# Only select finalized records. Stop if a listed record cannot be retrieved.
export_workbook <- function(storage, destination) {
  keys <- sort(grep("^[1-3]_SWP[0-9]{3}[.]json$", storage$files(), value = TRUE))
  # Allow a first-time visitor to inspect the schema before any submission.
  if (!length(keys)) {
    template <- identify_exam("SWP001", 1)
    template$etiqueta_evaluador <- template$tipo_acceso <- ""
    template$fecha_guardado <- "2000-01-01T00:00:00Z"
    empty <- export_row(template)[0, ]
    writexl::write_xlsx(list(Evaluaciones = empty, Diccionario = export_dictionary()), destination)
    return(invisible(NULL))
  }
  rows <- lapply(keys, function(key) {
    record <- storage$read(key)
    stopifnot(identical(key, paste0(record$id_evaluador, "_", record$id_archivo, ".json")))
    export_row(record)
  })
  data <- do.call(rbind, rows)
  stopifnot(!anyDuplicated(data$id_archivo))
  writexl::write_xlsx(list(Evaluaciones = data, Diccionario = export_dictionary()), destination)
}
