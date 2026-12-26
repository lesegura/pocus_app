# Build one typed row per submitted exam with stable columns across modalities.
export_row <- function(record) {
  base_keys <- c("id_archivo", "id_paciente", "tipo_evaluacion", "id_evaluador",
                 "nombre_evaluador", "etiqueta_evaluador", "tipo_acceso")
  key <- record$id_archivo
  exam <- identify_exam(key, record$id_evaluador)
  stopifnot(!is.null(exam), exam$id_paciente == record$id_paciente,
            exam$tipo_evaluacion == record$tipo_evaluacion)
  row <- record[base_keys]
  # Never guess where a legacy full name should be split.
  for (field in c("nombres_evaluador", "apellidos_evaluador")) {
    row[[field]] <- if (length(record[[field]])) record[[field]] else NA_character_
  }
  row$evaluacion <- c("POCUS 1", "POCUS 2", "POCUS 3", "Ecocardiograma transtorácico")[exam$tipo_evaluacion]
  numeric_keys <- c(spec$key, "tiempo_interpretacion_min")
  for (field in numeric_keys) {
    value <- record[[field]]
    row[[field]] <- if (!length(value)) NA_real_ else as.numeric(value)
  }
  row$fecha_guardado_utc <- as.POSIXct(record$fecha_guardado, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
  as.data.frame(row, stringsAsFactors = FALSE)
}

# Document the numeric codes and missing data conventions in Spanish.
export_dictionary <- function() {
  extra <- c(id_archivo = "Identificador SWP", id_paciente = "Paciente (1 a 60)",
             tipo_evaluacion = "1–3 = POCUS | 4 = Ecocardiograma transtorácico",
             evaluacion = "Nombre del estudio", id_evaluador = "Evaluador (1 a 3)",
             nombres_evaluador = "Nombre(s)", apellidos_evaluador = "Apellido(s)",
             nombre_evaluador = "Nombre completo", etiqueta_evaluador = "Evaluador asignado por cuenta",
             tipo_acceso = "Modalidad de ingreso", tiempo_interpretacion_min = "Minutos de interpretación",
             fecha_guardado_utc = "Fecha y hora de envío en UTC")
  # Keep the original wording alongside unique, view-specific analysis names.
  meta <- data.frame(variable = names(extra), descripcion = unname(extra), codigo = "",
                     vista = "", origen = "Registro", nombre_original = "", definicion = "", notas = "")
  clinical <- data.frame(variable = spec$key, descripcion = spec$title,
                         codigo = spec$coding, vista = spec$section,
                         origen = ifelse(spec$type == "calc", "Calculada", "Formulario"),
                         nombre_original = spec$original, definicion = spec$definition, notas = gsub(" | ", "\n", spec$notes, fixed = TRUE))
  clinical$origen[spec$key == "masa_vi_index"] <- "Después de unir ASC"
  clinical$notas[spec$key == "masa_vi_index"] <- "En blanco hasta unir ASC. Masa del VI (g) / ASC (m²)."
  clinical$codigo[spec$type == "visible"] <- "1 = Sí | 2 = No visible / no evaluable"
  rbind(meta, clinical)
}

# Only select finalized records. Stop if a listed record cannot be retrieved.
export_workbook <- function(storage, destination, extra = list()) {
  keys <- sort(grep("^[1-3]_SWP[0-9]{3}[.]json$", storage$files(), value = TRUE))
  # Allow a first-time visitor to inspect the schema before any submission.
  if (!length(keys)) {
    template <- identify_exam("SWP001", 1)
    template$etiqueta_evaluador <- template$tipo_acceso <- ""
    template$fecha_guardado <- "2000-01-01T00:00:00Z"
    empty <- export_row(template)[0, ]
    writexl::write_xlsx(c(list(Evaluaciones = empty, Diccionario = export_dictionary()), extra), destination)
    return(invisible(NULL))
  }
  rows <- lapply(keys, function(key) {
    record <- storage$read(key)
    stopifnot(identical(key, paste0(record$id_evaluador, "_", record$id_archivo, ".json")))
    export_row(record)
  })
  data <- do.call(rbind, rows)
  stopifnot(!anyDuplicated(data$id_archivo))
  writexl::write_xlsx(c(list(Evaluaciones = data, Diccionario = export_dictionary()), extra), destination)
}
