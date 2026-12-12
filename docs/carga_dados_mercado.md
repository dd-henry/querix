# Dados de mercado para testes

## Objetivo

Manter um conjunto reproduzível de dados sintéticos para exercitar consultas
analíticas sobre vendas, produtos, clientes, estoque, promoções e entregas. Os
registros `QXTEST` não representam pessoas, empresas ou preços reais e não devem
ser usados para decisões de negócio.

## Diagnóstico inicial

O projeto Supabase `ask-sql`, branch `main` (Production), já continha duas
famílias de tabelas no schema `public`:

- Tabelas operacionais da aplicação: `profiles` e `ask_sql_*` para conexões,
  conversas, histórico, consultas salvas e favoritos.
- Tabelas do mercado: `categorias`, `clientes`, `entregas`, `fornecedores`,
  `funcionarios`, `itens_venda`, `lotes`, `movimentacoes_estoque`, `produtos`,
  `promocoes`, `promocoes_produtos` e `vendas`.

As tabelas de mercado já tinham relações adequadas entre vendas, itens,
produtos, clientes, funcionários, estoque, lotes, promoções e entregas. Portanto,
não foi necessário criar tabelas nem alterar o schema.

| Tabela | Antes | Depois |
|---|---:|---:|
| `categorias` | 11 | 11 |
| `clientes` | 10 | 58 |
| `entregas` | 5 | 185 |
| `fornecedores` | 8 | 8 |
| `funcionarios` | 6 | 6 |
| `itens_venda` | 52 | 2.152 |
| `lotes` | 5 | 125 |
| `movimentacoes_estoque` | 4 | 1.984 |
| `produtos` | 28 | 88 |
| `promocoes` | 3 | 27 |
| `promocoes_produtos` | 7 | 127 |
| `vendas` | 30 | 630 |

Antes da carga, as 30 vendas cobriam somente julho e agosto de 2026: 24
concluídas e 6 canceladas. Havia 28 produtos, 10 clientes e pouca variedade de
entregas e movimentações de estoque.

## Carga aplicada

O arquivo [`database/seed_market_data.sql`](../database/seed_market_data.sql)
insere dados em uma transação e pode ser executado novamente sem duplicar os
registros identificados. A carga foi executada e verificada no Supabase atual.
Ela não altera ou apaga linhas existentes e não cria tabelas permanentes.

| Entidade sintética | Novos registros | Variações cobertas |
|---|---:|---|
| Produtos | 60 | 12 famílias de produtos, 10 marcas, unidades `UN`, `KG`, `L`, `CX`, `PCT`, preços, categorias e fornecedores existentes |
| Clientes | 48 | Cadastros em datas variadas, estados ativo/inativo e identificadores claramente falsos |
| Vendas | 600 | 2 a 5 itens por venda, quatro meios de pagamento e datas de jan/2022 a nov/2026 |
| Status de venda | 540 concluídas, 60 canceladas | Permite testar filtros e comparar receita bruta e cancelamentos |
| Promoções | 24 | Desconto percentual ou fixo, períodos históricos e uma campanha ativa |
| Produtos em promoção | 120 vínculos | Cinco produtos por campanha |
| Lotes | 120 | Dois lotes por produto, fabricação e vencimento em datas variadas |
| Entregas | 180 | Estados `entregue`, `pendente`, `em_rota` e `falhou`, com frete e datas estimadas |
| Movimentações de estoque | 1.980 | Saldo inicial e saídas relacionadas a itens de vendas concluídas |

Clientes usam nomes `CLIENTE TESTE`, e-mails `@example.test` e CPFs com prefixo
`QXTEST`; produtos, campanhas, lotes, entregas e movimentos também levam esse
marcador. A receita da venda é calculada a partir dos subtotais dos itens menos
eventual desconto. Os itens conservam o preço da venda. Assim, consultas de
receita devem continuar usando `vendas.valor_total`; consultas de valor vendido
por produto devem usar `itens_venda.subtotal`.

## Como repetir e testar

Execute o conteúdo de `database/seed_market_data.sql` no SQL Editor do projeto
Supabase que contém as tabelas de mercado. O script verifica as constraints do
schema e usa a transação para impedir uma carga parcial. Execute-o somente no
banco de teste/mercado esperado; o Supabase estava na branch `main` (Production)
durante esta carga.

Após a execução, confira as contagens da tabela acima e faça perguntas como:

- Quais produtos tiveram maior quantidade vendida em agosto de 2024?
- Como a receita mensal evoluiu de 2022 a 2026, excluindo vendas canceladas?
- Qual foi a participação de cada meio de pagamento por mês?
- Quais funcionários tiveram mais vendas concluídas?
- Quais categorias têm mais produtos abaixo do estoque mínimo?
- Quais promoções coincidiram com aumento de quantidade vendida?
- Qual a taxa de entregas pendentes ou falhas por mês?
- Quais produtos têm lotes próximos do vencimento?

Esses cenários verificam agregações, junções, filtros de status, datas,
dimensões, métricas e períodos longos. Eles não demonstram acurácia de mercado:
os valores são artificiais, determinísticos e gerados para teste.

## Novas tabelas possíveis

Não criei novas tabelas nesta etapa. O schema atual já oferece relações
suficientes para testar as perguntas de vendas e operação, e novas tabelas
exigiriam decidir regras de negócio, segurança, relacionamentos e atualização do
perfil de schema usado pelo chat. Para uma próxima evolução, as opções mais
úteis seriam:

1. `devolucoes` e `itens_devolucao`, para motivos, datas, reembolsos e receita
   líquida após devoluções.
2. `metas_venda`, para comparar metas mensais por funcionário ou categoria com
   vendas realizadas.
3. `canais_venda`, ligado a `vendas`, para análises de loja física, site,
   aplicativo e telefone.
4. `avaliacoes_produtos`, para notas e comentários sintéticos por produto e
   período.

Antes de criar qualquer uma, definir os contratos de consulta e retenção e
validar as políticas de acesso. As tabelas públicas observadas estavam com RLS
desabilitado; esta carga não alterou essa configuração. Não inclua dados pessoais
reais no seed.