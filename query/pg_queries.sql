-- -----------------------------------------
-- 1. PROPRIETE ARETE CROISSANTE
-- -----------------------------------------

-- Cypher 25 allReduce : chemins longueur 10 avec from_seq croissant
EXPLAIN (ANALYZE, BUFFERS)
WITH RECURSIVE chemins AS (
  SELECT
    c.gare1_id, c.gare2_id,
    ARRAY[c.gare1_id, c.gare2_id]::varchar[] AS path_nodes,
    ARRAY[c.from_seq]::integer[] AS seqs,
    1 AS depth
  FROM transport.connections c
  WHERE c.from_seq IS NOT NULL

  UNION ALL

  SELECT
    nxt.gare1_id, nxt.gare2_id,
    ch.path_nodes || nxt.gare2_id,
    ch.seqs || nxt.from_seq,
    ch.depth + 1
  FROM chemins ch
  JOIN transport.connections nxt ON nxt.gare1_id = ch.gare2_id
  WHERE ch.depth < 6
    AND nxt.from_seq > ch.seqs[array_length(ch.seqs, 1)]
),
limited AS (SELECT * FROM chemins LIMIT 10000)
SELECT DISTINCT
  array_agg(s.name ORDER BY idx) AS gares,
  l.depth AS longueur,
  l.seqs AS from_seqs
FROM limited l
JOIN LATERAL unnest(l.path_nodes) WITH ORDINALITY AS u(node_id, idx) ON true
JOIN transport.stations s ON s.id = u.node_id
GROUP BY l.path_nodes, l.depth, l.seqs
LIMIT 20;


-- -----------------------------------------
-- 2. QUANTIFIED PATH PATTERN
-- -----------------------------------------

-- Cypher 25 QPP : zone 5, 4 à 6 gares, from_seq croissant
EXPLAIN (ANALYZE, BUFFERS)
WITH RECURSIVE qpp_zone5 AS (
  SELECT
    c.gare1_id, c.gare2_id,
    ARRAY[c.gare1_id, c.gare2_id]::varchar[] AS path_nodes,
    ARRAY[c.from_seq]::integer[] AS seqs,
    1 AS depth
  FROM transport.connections c
  JOIN transport.stations s1 ON s1.id = c.gare1_id AND s1.zone_id = '5'
  JOIN transport.stations s2 ON s2.id = c.gare2_id AND s2.zone_id = '5'
  WHERE c.from_seq IS NOT NULL

  UNION ALL

  SELECT
    nxt.gare1_id, nxt.gare2_id,
    qpp.path_nodes || nxt.gare2_id,
    qpp.seqs || nxt.from_seq,
    qpp.depth + 1
  FROM qpp_zone5 qpp
  JOIN transport.connections nxt ON nxt.gare1_id = qpp.gare2_id
  JOIN transport.stations s_to ON s_to.id = nxt.gare2_id AND s_to.zone_id = '5'
  WHERE qpp.depth BETWEEN 1 AND 4
    AND nxt.from_seq > qpp.seqs[array_length(qpp.seqs, 1)]
)
SELECT
  array_agg(s.name ORDER BY idx) AS itineraire,
  qpp.seqs AS sequences,
  qpp.depth + 1 AS longueur_gares
FROM qpp_zone5 qpp
JOIN LATERAL unnest(qpp.path_nodes) WITH ORDINALITY AS u(node_id, idx) ON true
JOIN transport.stations s ON s.id = u.node_id
GROUP BY qpp.path_nodes, qpp.seqs, qpp.depth
ORDER BY longueur_gares
LIMIT 10;


-- -----------------------------------------
-- 3. PLUS COURTS CHEMINS
-- -----------------------------------------

EXPLAIN (ANALYZE, BUFFERS)
WITH RECURSIVE bfs AS (
  SELECT
    s_start.id AS current_id,
    ARRAY[s_start.id]::varchar[] AS path_nodes,
    0 AS depth
  FROM transport.stations s_start
  WHERE s_start.name = 'Gare du Nord'

  UNION ALL

  SELECT
    c.gare2_id AS current_id,
    bfs.path_nodes || c.gare2_id AS path_nodes,
    bfs.depth + 1 AS depth
  FROM bfs
  JOIN transport.connections c ON c.gare1_id = bfs.current_id
  WHERE NOT c.gare2_id = ANY(bfs.path_nodes)
    AND bfs.depth < 6
)
SELECT
  array_agg(s.name ORDER BY idx) AS chemin,
  bfs.depth AS nb_sauts,
  bfs.path_nodes
FROM bfs
JOIN transport.stations s_target ON s_target.name = 'Cergy le Haut'
JOIN LATERAL unnest(bfs.path_nodes) WITH ORDINALITY AS u(node_id, idx) ON true
JOIN transport.stations s ON s.id = u.node_id
WHERE bfs.current_id = s_target.id
GROUP BY bfs.path_nodes, bfs.depth
ORDER BY nb_sauts
LIMIT 1;

-- -----------------------------------------
-- 4. PLUS COURTS CHEMINS
-- -----------------------------------------

-- Dijkstra limité profondeur : Gare du Nord → Port Royal
EXPLAIN (ANALYZE, BUFFERS)
WITH RECURSIVE chemins_limits AS (
  SELECT
    s_start.id AS current_id,
    ARRAY[s_start.id]::varchar[] AS path_nodes,
    0 AS total_time,
    0 AS depth
  FROM transport.stations s_start
  WHERE s_start.name = 'Gare du Nord'

  UNION ALL

  SELECT
    c.gare2_id,
    ch.path_nodes || c.gare2_id,
    ch.total_time + COALESCE(c.travel_time_min, 0),
    ch.depth + 1
  FROM chemins_limits ch
  JOIN transport.connections c ON c.gare1_id = ch.current_id
  WHERE NOT c.gare2_id = ANY(ch.path_nodes)
    AND ch.depth < 5
)
SELECT
  array_agg(s.name ORDER BY idx) AS path,
  cl.total_time AS totalCost
FROM chemins_limits cl
JOIN transport.stations s_target ON s_target.name = 'Port Royal'
JOIN LATERAL unnest(cl.path_nodes) WITH ORDINALITY AS u(node_id, idx) ON true
JOIN transport.stations s ON s.id = u.node_id
WHERE cl.current_id = s_target.id
GROUP BY cl.path_nodes, cl.total_time  
ORDER BY totalCost
LIMIT 1;


-- -----------------------------------------
-- 5. ALGOS GRAPHE SIMPLES
-- -----------------------------------------

-- Single Source Shortest Path (hops) : depuis Dreux profondeur 1-5
EXPLAIN (ANALYZE, BUFFERS)
WITH RECURSIVE sssp_hops AS (
  SELECT
    s_start.id AS current_id,
    ARRAY[s_start.id]::varchar[] AS path,
    0 AS hops
  FROM transport.stations s_start
  WHERE s_start.name = 'Dreux'

  UNION ALL

  SELECT
    c.gare2_id,
    sh.path || c.gare2_id,
    sh.hops + 1
  FROM sssp_hops sh
  JOIN transport.connections c ON c.gare1_id = sh.current_id
  WHERE NOT c.gare2_id = ANY(sh.path)
    AND sh.hops < 5
)
SELECT DISTINCT ON (current_id)
  s.name AS station,
  sh.hops
FROM sssp_hops sh
JOIN transport.stations s ON s.id = sh.current_id
ORDER BY current_id, hops
LIMIT 20;


-- Single Source Shortest Path (time) : depuis Dreux profondeur 1-5
EXPLAIN (ANALYZE, BUFFERS)
WITH RECURSIVE sssp_time AS (
  SELECT
    s_start.id AS current_id,
    ARRAY[s_start.id]::varchar[] AS path,
    0 AS travel_time
  FROM transport.stations s_start
  WHERE s_start.name = 'Dreux'

  UNION ALL

  SELECT
    c.gare2_id,
    st.path || c.gare2_id,
    st.travel_time + COALESCE(c.travel_time_min, 0)
  FROM sssp_time st
  JOIN transport.connections c ON c.gare1_id = st.current_id
  WHERE NOT c.gare2_id = ANY(st.path)
    AND array_length(st.path, 1) < 5
)
SELECT DISTINCT ON (current_id)
  s.name AS station,
  st.travel_time
FROM sssp_time st
JOIN transport.stations s ON s.id = st.current_id
ORDER BY current_id, travel_time
LIMIT 20;


-- Random Walk : chemin aléatoire depuis La Verrière
EXPLAIN (ANALYZE, BUFFERS)
WITH RECURSIVE random_walk AS (
  SELECT
    s_start.id AS current_id,
    ARRAY[s_start.id]::varchar[] AS path_nodes,
    0 AS depth
  FROM transport.stations s_start
  WHERE s_start.name = 'La Verrière'

  UNION ALL

  SELECT
    c.gare2_id,
    rw.path_nodes || c.gare2_id,
    rw.depth + 1
  FROM random_walk rw
  JOIN LATERAL (
    SELECT c.gare2_id, c.gare1_id
    FROM transport.connections c
    WHERE c.gare1_id = rw.current_id
      AND NOT c.gare2_id = ANY(rw.path_nodes)
    ORDER BY random()
    LIMIT 1
  ) c ON true
  WHERE rw.depth < 8
)
SELECT
  array_agg(s.name ORDER BY idx) AS gares,
  rw.depth AS longueur
FROM random_walk rw
JOIN LATERAL unnest(rw.path_nodes) WITH ORDINALITY AS u(node_id, idx) ON true
JOIN transport.stations s ON s.id = u.node_id
GROUP BY rw.path_nodes, rw.depth
LIMIT 1;
