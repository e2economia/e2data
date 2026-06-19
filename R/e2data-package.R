#' e2data: Cliente R para a API E2+ Macro Data
#'
#' Acesso programático à API E2+ Macro Data para consulta de séries econômicas
#' brasileiras, incluindo histórico e projeções por cenário (base, otimista e
#' pessimista) nas frequências mensal, trimestral e anual.
#'
#' Funções principais:
#' - [e2_get()] — buscar observações históricas e/ou projeções
#' - [e2_catalog()] — listar séries disponíveis com filtros
#' - [e2_series()] — metadados de uma série específica
#' - [e2_health()] — verificar status da API
#' - [e2_conectar()] — conectar com retentativas automáticas
#'
#' @keywords internal
"_PACKAGE"

#' @importFrom httr2 request req_body_form req_error req_perform req_headers
#' @importFrom httr2 req_url_query resp_status resp_body_string resp_body_json
#' @importFrom tidyr pivot_wider
#' @importFrom dplyr arrange
#' @importFrom utils flush.console
NULL
