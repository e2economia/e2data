# e2data

Cliente R para a **API E2+ Macro Data** — acesso a séries econômicas brasileiras com suporte a histórico e projeções por cenário.

## Instalação

```r
# instalar via GitHub
remotes::install_github("e2economia/e2data")
```

## Configuração

As credenciais de acesso são fornecidas pela E2+ Economia e devem ser definidas como variáveis de ambiente antes de usar o pacote.

**Opção 1 — script `config.R`** (recomendado)

Crie um arquivo `config.R` com suas credenciais e dê `source()` antes de usar o pacote:

```r
# config.R
Sys.setenv(
  E2_TENANT_ID       = "seu-tenant-id",
  E2_CLIENT_ID       = "seu-client-id",
  E2_CLIENT_SECRET   = "seu-client-secret",
  E2_API_SCOPE       = "api://seu-api-application-id/.default",
  E2_API_BASE_URL    = "https://sua-api.azurewebsites.net/api"
)
```

```r
source("config.R")
library(e2data)
```

> **Importante:** nunca compartilhe ou publique o `config.R`. Adicione-o ao `.gitignore`.

**Opção 2 — `.Renviron`**

Para persistir entre sessões sem precisar de `source()`, adicione as variáveis ao `.Renviron` do projeto ou usuário (`usethis::edit_r_environ()`).

## Uso

```r
library(e2data)

# Verificar conexão
e2_conectar()

# Buscar série histórica
df <- e2_get("ipca_var", date_from = "2020-01-01")

# Buscar várias séries
df <- e2_get(c("ipca_var", "brl_eop", "selic_efet_anualzd"), date_from = "2020-01-01")

# Buscar com projeções
result <- e2_get(c("ipca_var", "brl_eop"), date_from = "2020-01-01", predict = TRUE)
result$historic       # histórico
result$pred_m_base    # projeção mensal cenário base
result$pred_y_pessim  # projeção anual cenário pessimista (NULL se indisponível)

# Explorar catálogo
catalogo <- e2_catalog()
catalogo <- e2_catalog(sector = "Preços")
catalogo <- e2_catalog(source = "IBGE", region = "Brasil")
catalogo <- e2_catalog(q = "IPCA")

# Metadados de uma série
meta <- e2_series("ipca_var")

# Status da API
e2_health()
```

## Funções

| Função | Descrição |
|---|---|
| `e2_get()` | Busca observações históricas e/ou projeções |
| `e2_catalog()` | Lista séries disponíveis com filtros opcionais |
| `e2_series()` | Retorna metadados de uma série específica |
| `e2_health()` | Verifica status da API |
| `e2_conectar()` | Conecta com até 7 tentativas automáticas |

## Licença

MIT
