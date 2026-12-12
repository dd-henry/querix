-- Synthetic Querix test data. Inserts are tagged and safe to rerun.
BEGIN;

WITH category_ids AS (
    SELECT id, ROW_NUMBER() OVER (ORDER BY id)::integer AS seq,
           COUNT(*) OVER ()::integer AS total
    FROM public.categorias
),
supplier_ids AS (
    SELECT id, ROW_NUMBER() OVER (ORDER BY id)::integer AS seq,
           COUNT(*) OVER ()::integer AS total
    FROM public.fornecedores
)
INSERT INTO public.produtos (
    codigo_barras, nome, marca, categoria_id, fornecedor_id,
    preco_custo, preco_venda, estoque_atual, estoque_minimo,
    unidade_medida, ativo
)
SELECT
    'QXTEST' || LPAD(g.n::text, 6, '0'),
    CASE g.n % 12
        WHEN 0 THEN 'Cafe torrado QX'
        WHEN 1 THEN 'Arroz integral QX'
        WHEN 2 THEN 'Feijao carioca QX'
        WHEN 3 THEN 'Leite UHT QX'
        WHEN 4 THEN 'Azeite extra virgem QX'
        WHEN 5 THEN 'Suco integral QX'
        WHEN 6 THEN 'Biscoito de aveia QX'
        WHEN 7 THEN 'Sabonete vegetal QX'
        WHEN 8 THEN 'Detergente concentrado QX'
        WHEN 9 THEN 'Racao para caes QX'
        WHEN 10 THEN 'Chocolate amargo QX'
        ELSE 'Farinha de trigo QX'
    END || ' ' || LPAD(g.n::text, 3, '0'),
    CASE g.n % 10
        WHEN 0 THEN 'Serra Alta'
        WHEN 1 THEN 'Campo Verde'
        WHEN 2 THEN 'Bom Dia'
        WHEN 3 THEN 'Casa Nova'
        WHEN 4 THEN 'VitaSul'
        WHEN 5 THEN 'Raiz Forte'
        WHEN 6 THEN 'Doce Vale'
        WHEN 7 THEN 'LimpaBem'
        WHEN 8 THEN 'PetMais'
        ELSE 'Sabor Real'
    END,
    c.id,
    s.id,
    ROUND((2 + (g.n * 17 % 900) / 100.0)::numeric, 2),
    ROUND(((2 + (g.n * 17 % 900) / 100.0) * (1.18 + (g.n % 6) * 0.06))::numeric, 2),
    50 + (g.n * 17 % 151),
    5 + (g.n % 16),
    CASE g.n % 5
        WHEN 0 THEN 'UN'
        WHEN 1 THEN 'KG'
        WHEN 2 THEN 'L'
        WHEN 3 THEN 'CX'
        ELSE 'PCT'
    END,
    g.n % 13 <> 0
FROM generate_series(1, 60) AS g(n)
JOIN category_ids c ON c.seq = ((g.n - 1) % c.total) + 1
JOIN supplier_ids s ON s.seq = ((g.n - 1) % s.total) + 1
ON CONFLICT (codigo_barras) DO NOTHING;

INSERT INTO public.clientes (
    nome_completo, cpf, email, telefone, data_cadastro, ativo
)
SELECT
    'CLIENTE TESTE ' || LPAD(g.n::text, 6, '0'),
    'QXTEST' || LPAD(g.n::text, 8, '0'),
    'qxtest.customer.' || LPAD(g.n::text, 6, '0') || '@example.test',
    NULL,
    TIMESTAMPTZ '2022-01-01 00:00:00+00' + ((g.n * 31) % 1500) * INTERVAL '1 day',
    g.n % 11 <> 0
FROM generate_series(1, 48) AS g(n)
ON CONFLICT (email) DO NOTHING;

CREATE TEMP TABLE _qxs_products ON COMMIT DROP AS
SELECT
    SUBSTRING(codigo_barras FROM '^QXTEST([0-9]{6})$')::integer AS seed_no,
    id,
    preco_venda,
    estoque_atual
FROM public.produtos
WHERE codigo_barras ~ '^QXTEST[0-9]{6}$';

CREATE TEMP TABLE _qxs_customers ON COMMIT DROP AS
SELECT
    SUBSTRING(email FROM 'qxtest\.customer\.([0-9]{6})@example\.test$')::integer AS seed_no,
    id
FROM public.clientes
WHERE email LIKE 'qxtest.customer.%@example.test';

CREATE TEMP TABLE _qxs_staff ON COMMIT DROP AS
SELECT id, ROW_NUMBER() OVER (ORDER BY id)::integer AS seq,
       COUNT(*) OVER ()::integer AS total
FROM public.funcionarios;

CREATE TEMP TABLE _qxs_sale_base ON COMMIT DROP AS
SELECT
    g.n AS seed_no,
    c.id AS cliente_id,
    f.id AS funcionario_id,
    TIMESTAMPTZ '2022-01-01 08:00:00+00'
        + ((g.n - 1) % 59) * INTERVAL '1 month'
        + ((g.n * 7) % 27) * INTERVAL '1 day'
        + ((g.n * 11) % 12) * INTERVAL '1 hour' AS data_hora,
    CASE WHEN g.n % 10 = 0 THEN 'cancelada' ELSE 'concluida' END AS status,
    CASE g.n % 4
        WHEN 0 THEN 'dinheiro'
        WHEN 1 THEN 'debito'
        WHEN 2 THEN 'credito'
        ELSE 'pix'
    END AS forma_pagamento
FROM generate_series(1, 600) AS g(n)
JOIN _qxs_customers c ON c.seed_no = ((g.n - 1) % 48) + 1
JOIN _qxs_staff f ON f.seq = ((g.n - 1) % f.total) + 1;

CREATE TEMP TABLE _qxs_items ON COMMIT DROP AS
SELECT
    s.seed_no,
    line.line_no,
    p.id AS produto_id,
    1 + ((s.seed_no + line.line_no * 3) % 8) AS quantidade,
    p.preco_venda AS preco_unitario,
    ROUND(
        p.preco_venda * (1 + ((s.seed_no + line.line_no * 3) % 8)),
        2
    ) AS subtotal
FROM _qxs_sale_base s
CROSS JOIN LATERAL GENERATE_SERIES(1, 2 + (s.seed_no % 4)) AS line(line_no)
JOIN _qxs_products p
  ON p.seed_no = ((s.seed_no * 7 + line.line_no * 11 - 1) % 60) + 1;

CREATE TEMP TABLE _qxs_sales ON COMMIT DROP AS
WITH totals AS (
    SELECT seed_no, SUM(subtotal) AS gross_total
    FROM _qxs_items
    GROUP BY seed_no
)
SELECT
    b.*,
    t.gross_total,
    CASE WHEN b.seed_no % 5 = 0 THEN ROUND(t.gross_total * 0.05, 2)
         ELSE 0::numeric END AS desconto,
    t.gross_total - CASE WHEN b.seed_no % 5 = 0
                         THEN ROUND(t.gross_total * 0.05, 2)
                         ELSE 0::numeric END AS valor_total
FROM _qxs_sale_base b
JOIN totals t USING (seed_no);

INSERT INTO public.vendas (
    cliente_id, funcionario_id, data_hora, status,
    forma_pagamento, valor_total, desconto
)
SELECT
    s.cliente_id, s.funcionario_id, s.data_hora, s.status,
    s.forma_pagamento, s.valor_total, s.desconto
FROM _qxs_sales s
WHERE NOT EXISTS (
    SELECT 1
    FROM public.vendas v
    WHERE v.cliente_id = s.cliente_id
      AND v.data_hora = s.data_hora
);

INSERT INTO public.itens_venda (
    venda_id, produto_id, quantidade, preco_unitario, subtotal
)
SELECT
    v.id, i.produto_id, i.quantidade, i.preco_unitario, i.subtotal
FROM _qxs_items i
JOIN _qxs_sales s USING (seed_no)
JOIN public.vendas v
  ON v.cliente_id = s.cliente_id
 AND v.data_hora = s.data_hora
WHERE NOT EXISTS (
    SELECT 1
    FROM public.itens_venda existing
    WHERE existing.venda_id = v.id
      AND existing.produto_id = i.produto_id
);

INSERT INTO public.movimentacoes_estoque (
    produto_id, tipo_movimentacao, quantidade, data_movimentacao, motivo
)
SELECT
    p.id,
    'entrada',
    p.estoque_atual + COALESCE(
        SUM(i.quantidade) FILTER (WHERE s.status = 'concluida'), 0
    ),
    TIMESTAMPTZ '2022-01-01 00:00:00+00',
    'QXTEST carga inicial'
FROM _qxs_products p
LEFT JOIN _qxs_items i ON i.produto_id = p.id
LEFT JOIN _qxs_sales s ON s.seed_no = i.seed_no
GROUP BY p.id, p.estoque_atual
HAVING NOT EXISTS (
    SELECT 1
    FROM public.movimentacoes_estoque m
    WHERE m.produto_id = p.id
      AND m.motivo = 'QXTEST carga inicial'
);

INSERT INTO public.movimentacoes_estoque (
    produto_id, tipo_movimentacao, quantidade, data_movimentacao, motivo
)
SELECT
    i.produto_id,
    'saida',
    i.quantidade,
    s.data_hora,
    'QXTEST venda ' || LPAD(s.seed_no::text, 6, '0')
        || ' item ' || i.line_no
FROM _qxs_items i
JOIN _qxs_sales s USING (seed_no)
WHERE s.status = 'concluida'
  AND NOT EXISTS (
      SELECT 1
      FROM public.movimentacoes_estoque m
      WHERE m.produto_id = i.produto_id
        AND m.data_movimentacao = s.data_hora
        AND m.motivo = 'QXTEST venda ' || LPAD(s.seed_no::text, 6, '0')
            || ' item ' || i.line_no
  );

WITH lot_rows AS (
    SELECT
        p.seed_no,
        p.id AS produto_id,
        part.n AS part_no,
        CASE WHEN part.n = 1
             THEN DATE '2022-01-01' + ((p.seed_no * 17) % 900)
             ELSE DATE '2025-01-01' + ((p.seed_no * 13) % 600)
        END AS data_fabricacao,
        CASE WHEN part.n = 1 THEN p.estoque_atual / 2
             ELSE p.estoque_atual - (p.estoque_atual / 2)
        END AS quantidade
    FROM _qxs_products p
    CROSS JOIN GENERATE_SERIES(1, 2) AS part(n)
)
INSERT INTO public.lotes (
    produto_id, numero_lote, data_fabricacao, data_vencimento, quantidade
)
SELECT
    l.produto_id,
    'QXTEST-LOTE-' || LPAD(l.seed_no::text, 6, '0') || '-' || l.part_no,
    l.data_fabricacao,
    l.data_fabricacao + 180 + ((l.seed_no % 3) * 90),
    l.quantidade
FROM lot_rows l
WHERE NOT EXISTS (
    SELECT 1
    FROM public.lotes existing
    WHERE existing.numero_lote =
        'QXTEST-LOTE-' || LPAD(l.seed_no::text, 6, '0') || '-' || l.part_no
);

CREATE TEMP TABLE _qxs_promotions ON COMMIT DROP AS
SELECT
    g.n AS seed_no,
    'QXTEST campanha ' || LPAD(g.n::text, 3, '0') AS nome,
    CASE WHEN g.n = 24
         THEN TIMESTAMPTZ '2026-12-01 00:00:00+00'
         ELSE TIMESTAMPTZ '2023-01-01 00:00:00+00'
              + ((g.n - 1) * 60) * INTERVAL '1 day'
    END AS data_inicio,
    CASE WHEN g.n % 2 = 0 THEN 'percentual' ELSE 'valor_fixo' END AS tipo_desconto,
    CASE WHEN g.n % 2 = 0 THEN (5 + (g.n % 25))::numeric
         ELSE (2 + (g.n % 18))::numeric END AS valor_desconto,
    g.n = 24 AS ativo
FROM GENERATE_SERIES(1, 24) AS g(n);

INSERT INTO public.promocoes (
    nome, data_inicio, data_fim, tipo_desconto, valor_desconto, ativo
)
SELECT
    p.nome, p.data_inicio, p.data_inicio + INTERVAL '30 days',
    p.tipo_desconto, p.valor_desconto, p.ativo
FROM _qxs_promotions p
WHERE NOT EXISTS (
    SELECT 1 FROM public.promocoes existing WHERE existing.nome = p.nome
);

INSERT INTO public.promocoes_produtos (promocao_id, produto_id)
SELECT
    promo.id,
    product.id
FROM _qxs_promotions p
JOIN public.promocoes promo ON promo.nome = p.nome
CROSS JOIN GENERATE_SERIES(1, 5) AS item(item_no)
JOIN _qxs_products product
  ON product.seed_no = ((p.seed_no * 7 + item.item_no * 11 - 1) % 60) + 1
ON CONFLICT (promocao_id, produto_id) DO NOTHING;

INSERT INTO public.entregas (
    venda_id, endereco_completo, bairro, cep, taxa_frete,
    status, data_estimada, data_entrega
)
SELECT
    v.id,
    'Endereco QXTEST ' || LPAD(s.seed_no::text, 4, '0') || ', Curitiba PR',
    'QXTEST bairro ' || LPAD((s.seed_no % 8 + 1)::text, 2, '0'),
    '80000' || LPAD((s.seed_no % 1000)::text, 3, '0'),
    ROUND((3 + (s.seed_no % 20) * 0.75)::numeric, 2),
    CASE
        WHEN s.seed_no % 12 = 0 THEN 'falhou'
        WHEN s.seed_no % 6 = 0 THEN 'em_rota'
        WHEN s.seed_no % 5 = 0 THEN 'pendente'
        ELSE 'entregue'
    END,
    s.data_hora + INTERVAL '2 days',
    CASE WHEN s.seed_no % 12 <> 0
              AND s.seed_no % 6 <> 0
              AND s.seed_no % 5 <> 0
         THEN s.data_hora + INTERVAL '2 days'
              + (s.seed_no % 3) * INTERVAL '1 day'
         ELSE NULL
    END
FROM _qxs_sales s
JOIN public.vendas v
  ON v.cliente_id = s.cliente_id
 AND v.data_hora = s.data_hora
WHERE s.status = 'concluida'
  AND s.seed_no % 3 = 0
  AND NOT EXISTS (
      SELECT 1 FROM public.entregas e WHERE e.venda_id = v.id
  );

COMMIT;