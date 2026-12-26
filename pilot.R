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

# Load the ordered codebook and preserve the source wording in the Excel dictionary.
spec <- read.delim("codebook.tsv", quote = "", fileEncoding = "UTF-8",
                   stringsAsFactors = FALSE, check.names = FALSE)
stopifnot(!anyDuplicated(spec$key))
rownames(spec) <- spec$key

# Assign explicit codes. Visual estimates are separate from quantitative EF.
choices <- list(
  visible = c("Sí" = 1, "No visible / no evaluable" = 2),
  quality = c("Óptima" = 1, "Aceptable / subóptima" = 2, "Deficiente" = 3),
  finding = c("Sí" = 1, "No" = 2, "No determinable" = 3, "No evaluable" = 4),
  visual = c(">50 %" = 1, "≤50 %" = 2, "No evaluable" = 3),
  global = c(">50 %" = 1, "≤50 %" = 2, "No determinable" = 3, "No evaluable" = 4),
  long_region = c("Saco anterior" = 1, "Saco posterior" = 2, "Ambos" = 3),
  region = c("Saco anterior" = 1, "Saco posterior" = 2, "Saco lateral izquierdo" = 3,
             "Saco lateral derecho" = 4, "Dos o más regiones" = 5)
)

# Build the manual form only. Computed fields never reach the review modal.
manual <- spec$key[spec$type != "calc"]
questions <- setNames(lapply(manual, function(key) {
  item <- spec[key, ]
  label <- paste0(item$title, if (item$type == "mm") " (mm)" else "")
  if (item$type %in% names(choices)) list(label, choices[[item$type]]) else list(label)
}), manual)
exam_questions <- function(exam) questions
can_skip <- function(key) spec[key, "type"] == "mm"

# Use the same dependency rules on screen and when validating submissions.
parents <- function(key) {
  # Each section belongs to one window. Global EF relies on two views.
  if (key == "fevi_visual_global") return(c("vpel_visible", "papilar_visible"))
  window <- if (startsWith(spec[key, "section"], "VPEL")) "vpel" else
    if (key == "fevi_visual_papilar") "papilar" else sub("_.*", "", key)
  parent <- paste0(window, "_visible")
  if (key == parent) return(character())
  required <- parent

  # Aortic and mitral valve visibility have independent branches in long axis.
  if (grepl("^vpel_(va|vm)_", key) && !endsWith(key, "_visible")) {
    required <- c(required, sub("^(vpel_[a-z]+)_.*", "\\1_visible", key))
  }
  if (grepl("_(region|cantidad)$", key)) {
    required <- c(required, sub("_(region|cantidad)$", "_derrame", key))
  }
  required
}
applicable <- function(values) {
  keep <- vapply(names(values), function(key) {
    all(vapply(parents(key), function(parent) identical(values[[parent]], "1"), logical(1)))
  }, logical(1))
  values[keep]
}

# Validate categorical values against the codebook and keep unavailable separate.
valid_answer <- function(value, key) {
  if (length(value) != 1 || is.na(value)) return(FALSE)
  if (identical(value, "NE")) return(can_skip(key))
  question <- questions[[key]]
  if (length(question) == 2) return(value %in% question[[2]])
  number <- suppressWarnings(as.numeric(value))
  is.finite(number) && number >= 0 && number != 999
}

# Calculate only from observed inputs. No intermediate rounding before classification.
above_half <- function(percent) ifelse(is.finite(percent), ifelse(percent > 50, 1, 2), NA_real_)
derive <- function(x) {
  # Convert cardiac dimensions from millimeters to centimeters for volumes and mass.
  d <- x$vi_ddiast / 10
  s <- x$vi_dsist / 10
  septum <- x$septum_vi_diast / 10
  wall <- x$pp_vi_diast / 10
  volume <- function(cm) 7 * cm^3 / (2.4 + cm)
  mass <- 0.8 * 1.04 * ((d + septum + wall)^3 - d^3) + 0.6
  ratio <- function(a, b) if (isTRUE(b > 0)) a / b else NA_real_
  fevi <- 100 * ratio(volume(d) - volume(s), volume(d))
  collapse <- 100 * ratio(x$vci_esp - x$vci_ins, x$vci_esp)
  # ASC is joined downstream. Leave the index blank in the pilot dataset.
  list(vi_masa_estimada = mass, masa_vi_index = NA_real_,
       gpr = ratio(2 * wall, d), fevi_teicholz = fevi,
       fevi_teicholz_mayor_50 = above_half(fevi),
       vci_colresp = collapse, vci_colresp_mayor_50 = above_half(collapse))
}

# Preserve 999 for unavailable measurements only in raw data, never in arithmetic.
encode_answers <- function(values) {
  answers <- applicable(values)
  stopifnot(all(purrr::imap_lgl(answers, valid_answer)))
  raw <- setNames(lapply(manual, function(key) {
    value <- answers[[key]]
    if (is.null(value)) return(NA_real_)
    if (identical(value, "NE")) return(999)
    as.numeric(value)
  }), manual)
  # Apply the codebook's global visual EF codes when a required view is missing.
  absent <- sum(c(raw$vpel_visible, raw$papilar_visible) == 2, na.rm = TRUE)
  if (absent > 0) raw$fevi_visual_global <- if (absent == 2) 4 else 3
  clean <- purrr::imap(raw, function(value, key) {
    if (can_skip(key) && isTRUE(value == 999)) NA_real_ else value
  })
  c(raw, derive(clean))
}
