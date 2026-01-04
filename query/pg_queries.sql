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

                                                                           QUERY PLAN
----------------------------------------------------------------------------------------------------------------------------------------------------------------
 Limit  (cost=37996.82..37997.02 rows=20 width=100) (actual time=136.772..136.809 rows=20 loops=1)
   Buffers: shared hit=196, temp read=615 written=616
   CTE chemins
     ->  Recursive Union  (cost=0.00..20504.21 rows=117358 width=120) (actual time=0.009..11.223 rows=10000 loops=1)
           Buffers: shared hit=126
           ->  Seq Scan on connections c  (cost=0.00..96.88 rows=3388 width=120) (actual time=0.008..1.390 rows=3388 loops=1)
                 Filter: (from_seq IS NOT NULL)
                 Buffers: shared hit=63
           ->  Hash Join  (cost=139.23..1923.38 rows=11397 width=120) (actual time=1.848..7.561 rows=6612 loops=1)
                 Hash Cond: ((ch.gare2_id)::text = (nxt.gare1_id)::text)
                 Join Filter: (nxt.from_seq > ch.seqs[array_length(ch.seqs, 1)])
                 Rows Removed by Join Filter: 4843
                 Buffers: shared hit=63
                 ->  WorkTable Scan on chemins ch  (cost=0.00..762.30 rows=11293 width=286) (actual time=0.003..0.269 rows=2436 loops=1)
                       Filter: (depth < 6)
                 ->  Hash  (cost=96.88..96.88 rows=3388 width=56) (actual time=1.327..1.328 rows=3388 loops=1)
                       Buckets: 4096  Batches: 1  Memory Usage: 330kB
                       Buffers: shared hit=63
                       ->  Seq Scan on connections nxt  (cost=0.00..96.88 rows=3388 width=56) (actual time=0.007..0.325 rows=3388 loops=1)
                             Buffers: shared hit=63
   ->  Unique  (cost=17492.61..17502.61 rows=1000 width=100) (actual time=136.770..136.798 rows=20 loops=1)
         Buffers: shared hit=196, temp read=615 written=616
         ->  Sort  (cost=17492.61..17495.11 rows=1000 width=100) (actual time=136.768..136.775 rows=20 loops=1)
               Sort Key: (array_agg(s.name ORDER BY u.idx)), chemins.depth, chemins.seqs
               Sort Method: quicksort  Memory: 2818kB
               Buffers: shared hit=196, temp read=615 written=616
               ->  GroupAggregate  (cost=16180.28..17442.78 rows=1000 width=100) (actual time=98.160..115.181 rows=9708 loops=1)
                     Group Key: chemins.path_nodes, chemins.depth, chemins.seqs
                     Buffers: shared hit=191, temp read=615 written=616
                     ->  Sort  (cost=16180.28..16430.28 rows=100000 width=93) (actual time=97.919..102.956 rows=26612 loops=1)
                           Sort Key: chemins.path_nodes, chemins.depth, chemins.seqs, u.idx
                           Sort Method: external merge  Disk: 4920kB
                           Buffers: shared hit=191, temp read=615 written=616
                           ->  Hash Join  (cost=185.26..2747.96 rows=100000 width=93) (actual time=3.112..38.309 rows=26612 loops=1)
                                 Hash Cond: ((u.node_id)::text = (s.id)::text)
                                 Buffers: shared hit=188
                                 ->  Nested Loop  (cost=0.00..2300.00 rows=100000 width=108) (actual time=1.351..30.900 rows=26612 loops=1)
                                       Buffers: shared hit=126
                                       ->  Limit  (cost=0.00..200.00 rows=10000 width=504) (actual time=0.432..19.567 rows=10000 loops=1)
                                             Buffers: shared hit=126
                                             ->  CTE Scan on chemins  (cost=0.00..2347.16 rows=117358 width=504) (actual time=0.432..19.031 rows=10000 loops=1)
                                                   Buffers: shared hit=126
                                       ->  Function Scan on unnest u  (cost=0.00..0.10 rows=10 width=40) (actual time=0.001..0.001 rows=3 loops=10000)
                                 ->  Hash  (cost=116.78..116.78 rows=5478 width=40) (actual time=1.685..1.686 rows=5478 loops=1)
                                       Buckets: 8192  Batches: 1  Memory Usage: 456kB
                                       Buffers: shared hit=62
                                       ->  Seq Scan on stations s  (cost=0.00..116.78 rows=5478 width=40) (actual time=0.007..0.600 rows=5478 loops=1)

 Planning:
   Buffers: shared hit=86 dirtied=1
 Planning Time: 1.583 ms
 Execution Time: 139.145 ms
(52 rows)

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


                                                                           QUERY PLAN
-----------------------------------------------------------------------------------------------------------------------------------------------------------------
 Limit  (cost=713.67..713.69 rows=10 width=104) (actual time=259.389..259.405 rows=10 loops=1)
   Buffers: shared hit=75405 read=7, temp read=1598 written=1961
   CTE qpp_zone5
     ->  Recursive Union  (cost=136.88..587.83 rows=37 width=120) (actual time=0.697..57.579 rows=10669 loops=1)
           Buffers: shared hit=74208 read=7
           ->  Nested Loop  (cost=136.88..371.60 rows=27 width=120) (actual time=0.696..3.504 rows=869 loops=1)
                 Buffers: shared hit=3233
                 ->  Hash Join  (cost=136.60..242.38 rows=303 width=56) (actual time=0.685..1.575 rows=1036 loops=1)
                       Hash Cond: ((c.gare1_id)::text = (s1.id)::text)
                       Buffers: shared hit=125
                       ->  Seq Scan on connections c  (cost=0.00..96.88 rows=3388 width=56) (actual time=0.009..0.452 rows=3388 loops=1)
                             Filter: (from_seq IS NOT NULL)
                             Buffers: shared hit=63
                       ->  Hash  (cost=130.48..130.48 rows=490 width=23) (actual time=0.670..0.672 rows=490 loops=1)
                             Buckets: 1024  Batches: 1  Memory Usage: 33kB
                             Buffers: shared hit=62
                             ->  Seq Scan on stations s1  (cost=0.00..130.48 rows=490 width=23) (actual time=0.004..0.600 rows=490 loops=1)
                                   Filter: ((zone_id)::text = '5'::text)
                                   Rows Removed by Filter: 4988
                                   Buffers: shared hit=62
                 ->  Index Scan using stations_pkey on stations s2  (cost=0.28..0.43 rows=1 width=23) (actual time=0.001..0.001 rows=1 loops=1036)
                       Index Cond: ((id)::text = (c.gare2_id)::text)
                       Filter: ((zone_id)::text = '5'::text)
                       Rows Removed by Filter: 0
                       Buffers: shared hit=3108
           ->  Nested Loop  (cost=4.59..21.59 rows=1 width=120) (actual time=0.102..10.033 rows=1960 loops=5)
                 Buffers: shared hit=70975 read=7
                 ->  Nested Loop  (cost=4.30..21.15 rows=1 width=124) (actual time=0.096..5.982 rows=2278 loops=5)
                       Buffers: shared hit=36808 read=7
                       ->  WorkTable Scan on qpp_zone5 qpp_1  (cost=0.00..6.75 rows=1 width=286) (actual time=0.067..0.344 rows=1471 loops=5)
                             Filter: ((depth >= 1) AND (depth <= 4))
                             Rows Removed by Filter: 663
                       ->  Bitmap Heap Scan on connections nxt  (cost=4.30..14.39 rows=1 width=56) (actual time=0.003..0.003 rows=2 loops=7356)
                             Recheck Cond: ((qpp_1.gare2_id)::text = (gare1_id)::text)
                             Filter: (from_seq > (qpp_1.seqs)[array_length(qpp_1.seqs, 1)])
                             Rows Removed by Filter: 2
                             Heap Blocks: exact=22103
                             Buffers: shared hit=36808 read=7
                             ->  Bitmap Index Scan on idx_connections_gare1  (cost=0.00..4.30 rows=3 width=0) (actual time=0.001..0.001 rows=4 loops=7356)
                                   Index Cond: ((gare1_id)::text = (qpp_1.gare2_id)::text)
                                   Buffers: shared hit=14705 read=7
                 ->  Index Scan using stations_pkey on stations s_to  (cost=0.28..0.43 rows=1 width=23) (actual time=0.001..0.001 rows=1 loops=11389)
                       Index Cond: ((id)::text = (nxt.gare2_id)::text)
                       Filter: ((zone_id)::text = '5'::text)
                       Rows Removed by Filter: 0
                       Buffers: shared hit=34167
   ->  Sort  (cost=125.84..125.93 rows=37 width=104) (actual time=259.388..259.392 rows=10 loops=1)
         Sort Key: ((qpp.depth + 1))
         Sort Method: top-N heapsort  Memory: 29kB
         Buffers: shared hit=75405 read=7, temp read=1598 written=1961
         ->  GroupAggregate  (cost=119.86..125.04 rows=37 width=104) (actual time=220.803..257.873 rows=9407 loops=1)
               Group Key: qpp.path_nodes, qpp.seqs, qpp.depth
               Buffers: shared hit=75405 read=7, temp read=1598 written=1961
               ->  Sort  (cost=119.86..120.78 rows=370 width=93) (actual time=220.782..238.037 rows=48875 loops=1)
                     Sort Key: qpp.path_nodes, qpp.seqs, qpp.depth, u.idx
                     Sort Method: external merge  Disk: 12784kB
                     Buffers: shared hit=75405 read=7, temp read=1598 written=1961
                     ->  Nested Loop  (cost=0.29..104.07 rows=370 width=93) (actual time=0.737..102.893 rows=48875 loops=1)
                           Buffers: shared hit=75405 read=7, temp written=360
                           ->  Nested Loop  (cost=0.00..8.14 rows=370 width=108) (actual time=0.703..87.060 rows=48875 loops=1)
                                 Buffers: shared hit=74208 read=7, temp written=360
                                 ->  CTE Scan on qpp_zone5 qpp  (cost=0.00..0.74 rows=37 width=68) (actual time=0.699..70.857 rows=10669 loops=1)
                                       Buffers: shared hit=74208 read=7, temp written=360
                                 ->  Function Scan on unnest u  (cost=0.00..0.10 rows=10 width=40) (actual time=0.001..0.001 rows=5 loops=10669)
                           ->  Memoize  (cost=0.29..7.91 rows=1 width=40) (actual time=0.000..0.000 rows=1 loops=48875)
                                 Cache Key: u.node_id
                                 Cache Mode: logical
                                 Hits: 48476  Misses: 399  Evictions: 0  Overflows: 0  Memory Usage: 62kB
                                 Buffers: shared hit=1197
                                 ->  Index Scan using stations_pkey on stations s  (cost=0.28..7.90 rows=1 width=40) (actual time=0.001..0.001 rows=1 loops=399)
                                       Index Cond: ((id)::text = (u.node_id)::text)
                                       Buffers: shared hit=1197
 Planning:
   Buffers: shared hit=39 read=6
 Planning Time: 1.005 ms
 Execution Time: 261.781 ms
(76 rows)

(END)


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

                                                                                   QUERY PLAN
---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
 Limit  (cost=1272.46..1272.48 rows=1 width=68) (actual time=124.165..124.171 rows=0 loops=1)
   Buffers: shared hit=387 read=3, temp read=2215 written=4531
   CTE bfs
     ->  Recursive Union  (cost=4.34..1166.01 rows=697 width=62) (actual time=0.144..84.688 rows=61458 loops=1)
           Buffers: shared hit=384 read=2, temp read=2215 written=2215
           ->  Bitmap Heap Scan on stations s_start  (cost=4.34..25.37 rows=7 width=59) (actual time=0.142..0.151 rows=7 loops=1)
                 Recheck Cond: ((name)::text = 'Gare du Nord'::text)
                 Heap Blocks: exact=6
                 Buffers: shared hit=6 read=2
                 ->  Bitmap Index Scan on idx_stations_name  (cost=0.00..4.33 rows=7 width=0) (actual time=0.132..0.132 rows=7 loops=1)
                       Index Cond: ((name)::text = 'Gare du Nord'::text)
                       Buffers: shared read=2
           ->  Hash Join  (cost=1.86..113.37 rows=69 width=62) (actual time=1.774..6.804 rows=8779 loops=7)
                 Hash Cond: ((c.gare1_id)::text = (bfs_1.current_id)::text)
                 Join Filter: ((c.gare2_id)::text <> ALL ((bfs_1.path_nodes)::text[]))
                 Rows Removed by Join Filter: 3812
                 Buffers: shared hit=378, temp read=2215 written=2
                 ->  Seq Scan on connections c  (cost=0.00..96.88 rows=3388 width=52) (actual time=0.005..0.217 rows=3388 loops=6)
                       Buffers: shared hit=378
                 ->  Hash  (cost=1.57..1.57 rows=23 width=254) (actual time=1.747..1.747 rows=2164 loops=7)
                       Buckets: 16384 (originally 1024)  Batches: 1 (originally 1)  Memory Usage: 3579kB
                       Buffers: temp read=2215 written=2
                       ->  WorkTable Scan on bfs bfs_1  (cost=0.00..1.57 rows=23 width=254) (actual time=0.561..0.877 rows=2164 loops=7)
                             Filter: (depth < 6)
                             Rows Removed by Filter: 6616
                             Buffers: temp read=2215 written=2
   ->  GroupAggregate  (cost=106.44..106.67 rows=10 width=68) (actual time=124.164..124.166 rows=0 loops=1)
         Group Key: bfs.depth, bfs.path_nodes
         Buffers: shared hit=387 read=3, temp read=2215 written=4531
         ->  Sort  (cost=106.44..106.47 rows=10 width=61) (actual time=124.163..124.165 rows=0 loops=1)
               Sort Key: bfs.depth, bfs.path_nodes, u.idx
               Sort Method: quicksort  Memory: 25kB
               Buffers: shared hit=387 read=3, temp read=2215 written=4531
               ->  Nested Loop  (cost=11.59..106.28 rows=10 width=61) (actual time=124.158..124.160 rows=0 loops=1)
                     Buffers: shared hit=387 read=3, temp read=2215 written=4531
                     ->  Nested Loop  (cost=11.30..27.27 rows=10 width=76) (actual time=124.157..124.159 rows=0 loops=1)
                           Buffers: shared hit=387 read=3, temp read=2215 written=4531
                           ->  Hash Join  (cost=11.30..27.07 rows=1 width=36) (actual time=124.157..124.158 rows=0 loops=1)
                                 Hash Cond: ((bfs.current_id)::text = (s_target.id)::text)
                                 Buffers: shared hit=387 read=3, temp read=2215 written=4531
                                 ->  CTE Scan on bfs  (cost=0.00..13.94 rows=697 width=254) (actual time=0.146..118.842 rows=61458 loops=1)
                                       Buffers: shared hit=384 read=2, temp read=2215 written=4531
                                 ->  Hash  (cost=11.28..11.28 rows=2 width=23) (actual time=0.033..0.034 rows=2 loops=1)
                                       Buckets: 1024  Batches: 1  Memory Usage: 9kB
                                       Buffers: shared hit=3 read=1
                                       ->  Index Scan using idx_stations_name on stations s_target  (cost=0.28..11.28 rows=2 width=23) (actual time=0.028..0.030 rows=2 loops=1)
                                             Index Cond: ((name)::text = 'Cergy le Haut'::text)
                                             Buffers: shared hit=3 read=1
                           ->  Function Scan on unnest u  (cost=0.00..0.10 rows=10 width=40) (never executed)
                     ->  Index Scan using stations_pkey on stations s  (cost=0.28..7.90 rows=1 width=40) (never executed)
                           Index Cond: ((id)::text = (u.node_id)::text)
 Planning:
   Buffers: shared hit=6
 Planning Time: 0.454 ms
 Execution Time: 129.365 ms
(55 rows)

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

                                                                                   QUERY PLAN
---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
 Limit  (cost=1274.18..1274.20 rows=1 width=68) (actual time=29.939..29.946 rows=1 loops=1)
   Buffers: shared hit=806 read=1, temp read=409 written=922
   CTE chemins_limits
     ->  Recursive Union  (cost=4.34..1167.74 rows=697 width=66) (actual time=0.023..17.162 rows=15145 loops=1)
           Buffers: shared hit=323, temp read=409 written=409
           ->  Bitmap Heap Scan on stations s_start  (cost=4.34..25.37 rows=7 width=63) (actual time=0.022..0.030 rows=7 loops=1)
                 Recheck Cond: ((name)::text = 'Gare du Nord'::text)
                 Heap Blocks: exact=6
                 Buffers: shared hit=8
                 ->  Bitmap Index Scan on idx_stations_name  (cost=0.00..4.33 rows=7 width=0) (actual time=0.014..0.014 rows=7 loops=1)
                       Index Cond: ((name)::text = 'Gare du Nord'::text)
                       Buffers: shared hit=2
           ->  Hash Join  (cost=1.86..113.54 rows=69 width=66) (actual time=0.381..1.798 rows=2523 loops=6)
                 Hash Cond: ((c.gare1_id)::text = (ch.current_id)::text)
                 Join Filter: ((c.gare2_id)::text <> ALL ((ch.path_nodes)::text[]))
                 Rows Removed by Join Filter: 1043
                 Buffers: shared hit=315, temp read=409 written=1
                 ->  Seq Scan on connections c  (cost=0.00..96.88 rows=3388 width=56) (actual time=0.001..0.150 rows=3388 loops=5)
                       Buffers: shared hit=315
                 ->  Hash  (cost=1.57..1.57 rows=23 width=258) (actual time=0.365..0.365 rows=594 loops=6)
                       Buckets: 4096 (originally 1024)  Batches: 1 (originally 1)  Memory Usage: 762kB
                       Buffers: temp read=409 written=1
                       ->  WorkTable Scan on chemins_limits ch  (cost=0.00..1.57 rows=23 width=258) (actual time=0.215..0.264 rows=594 loops=6)
                             Filter: (depth < 5)
                             Rows Removed by Filter: 1931
                             Buffers: temp read=409 written=1
   ->  GroupAggregate  (cost=106.44..106.67 rows=10 width=68) (actual time=29.938..29.940 rows=1 loops=1)
         Group Key: cl.total_time, cl.path_nodes
         Buffers: shared hit=806 read=1, temp read=409 written=922
         ->  Sort  (cost=106.44..106.47 rows=10 width=61) (actual time=29.860..29.866 rows=121 loops=1)
               Sort Key: cl.total_time, cl.path_nodes, u.idx
               Sort Method: quicksort  Memory: 65kB
               Buffers: shared hit=806 read=1, temp read=409 written=922
               ->  Nested Loop  (cost=11.59..106.28 rows=10 width=61) (actual time=3.655..29.757 rows=160 loops=1)
                     Buffers: shared hit=806 read=1, temp read=409 written=922
                     ->  Nested Loop  (cost=11.30..27.27 rows=10 width=76) (actual time=3.643..29.534 rows=160 loops=1)
                           Buffers: shared hit=326 read=1, temp read=409 written=922
                           ->  Hash Join  (cost=11.30..27.07 rows=1 width=36) (actual time=3.636..29.485 rows=32 loops=1)
                                 Hash Cond: ((cl.current_id)::text = (s_target.id)::text)
                                 Buffers: shared hit=326 read=1, temp read=409 written=922
                                 ->  CTE Scan on chemins_limits cl  (cost=0.00..13.94 rows=697 width=254) (actual time=0.025..28.259 rows=15145 loops=1)
                                       Buffers: shared hit=323, temp read=409 written=922
                                 ->  Hash  (cost=11.28..11.28 rows=2 width=23) (actual time=0.069..0.070 rows=2 loops=1)
                                       Buckets: 1024  Batches: 1  Memory Usage: 9kB
                                       Buffers: shared hit=3 read=1
                                       ->  Index Scan using idx_stations_name on stations s_target  (cost=0.28..11.28 rows=2 width=23) (actual time=0.064..0.066 rows=2 loops=1)
                                             Index Cond: ((name)::text = 'Port Royal'::text)
                                             Buffers: shared hit=3 read=1
                           ->  Function Scan on unnest u  (cost=0.00..0.10 rows=10 width=40) (actual time=0.001..0.001 rows=5 loops=32)
                     ->  Index Scan using stations_pkey on stations s  (cost=0.28..7.90 rows=1 width=40) (actual time=0.001..0.001 rows=1 loops=160)
                           Index Cond: ((id)::text = (u.node_id)::text)
                           Buffers: shared hit=480
 Planning Time: 0.289 ms
 Execution Time: 30.871 ms
(54 rows)

(END)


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

                                                                        QUERY PLAN
-----------------------------------------------------------------------------------------------------------------------------------------------------------
 Limit  (cost=1005.15..1056.30 rows=20 width=239) (actual time=19.203..20.918 rows=20 loops=1)
   Buffers: shared hit=13325 read=1
   CTE sssp_hops
     ->  Recursive Union  (cost=0.28..990.05 rows=212 width=62) (actual time=0.059..12.712 rows=6602 loops=1)
           Buffers: shared hit=11216 read=1
           ->  Index Scan using idx_stations_name on stations s_start  (cost=0.28..11.28 rows=2 width=59) (actual time=0.058..0.078 rows=3 loops=1)
                 Index Cond: ((name)::text = 'Dreux'::text)
                 Buffers: shared hit=4 read=1
           ->  Nested Loop  (cost=3.73..97.67 rows=21 width=62) (actual time=0.083..1.851 rows=1100 loops=6)
                 Buffers: shared hit=11212
                 ->  WorkTable Scan on sssp_hops sh_1  (cost=0.00..0.45 rows=7 width=254) (actual time=0.075..0.113 rows=310 loops=6)
                       Filter: (hops < 5)
                       Rows Removed by Filter: 790
                 ->  Bitmap Heap Scan on connections c  (cost=3.73..13.84 rows=3 width=52) (actual time=0.002..0.004 rows=4 loops=1862)
                       Recheck Cond: ((gare1_id)::text = (sh_1.current_id)::text)
                       Filter: ((gare2_id)::text <> ALL ((sh_1.path)::text[]))
                       Rows Removed by Filter: 2
                       Heap Blocks: exact=7488
                       Buffers: shared hit=11212
                       ->  Bitmap Index Scan on idx_connections_gare1  (cost=0.00..3.73 rows=3 width=0) (actual time=0.001..0.001 rows=6 loops=1862)
                             Index Cond: ((gare1_id)::text = (sh_1.current_id)::text)
                             Buffers: shared hit=3724
   ->  Unique  (cost=15.10..526.65 rows=200 width=239) (actual time=19.202..20.912 rows=20 loops=1)
         Buffers: shared hit=13325 read=1
         ->  Incremental Sort  (cost=15.10..526.12 rows=212 width=239) (actual time=19.201..20.827 rows=1136 loops=1)
               Sort Key: sh.current_id, sh.hops
               Presorted Key: sh.current_id
               Full-sort Groups: 10  Sort Method: quicksort  Average Memory: 27kB  Peak Memory: 27kB
               Pre-sorted Groups: 8  Sort Method: quicksort  Average Memory: 34kB  Peak Memory: 34kB
               Buffers: shared hit=13325 read=1
               ->  Merge Join  (cost=12.71..516.58 rows=212 width=239) (actual time=18.988..20.459 rows=1184 loops=1)
                     Merge Cond: ((s.id)::text = (sh.current_id)::text)
                     Buffers: shared hit=13325 read=1
                     ->  Index Scan using stations_pkey on stations s  (cost=0.28..487.27 rows=5478 width=40) (actual time=0.019..1.009 rows=4770 loops=1)
                           Buffers: shared hit=2109
                     ->  Sort  (cost=12.43..12.96 rows=212 width=222) (actual time=18.801..18.853 rows=1184 loops=1)
                           Sort Key: sh.current_id
                           Sort Method: quicksort  Memory: 579kB
                           Buffers: shared hit=11216 read=1
                           ->  CTE Scan on sssp_hops sh  (cost=0.00..4.24 rows=212 width=222) (actual time=0.061..17.010 rows=6602 loops=1)
                                 Buffers: shared hit=11216 read=1
 Planning Time: 0.251 ms
 Execution Time: 21.661 ms
(43 rows)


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

                                                                        QUERY PLAN
-----------------------------------------------------------------------------------------------------------------------------------------------------------
 Limit  (cost=1005.65..1056.80 rows=20 width=239) (actual time=5.398..7.659 rows=20 loops=1)
   Buffers: shared hit=4661
   CTE sssp_time
     ->  Recursive Union  (cost=0.28..990.55 rows=212 width=62) (actual time=0.014..3.478 rows=1862 loops=1)
           Buffers: shared hit=2535
           ->  Index Scan using idx_stations_name on stations s_start  (cost=0.28..11.28 rows=2 width=59) (actual time=0.012..0.016 rows=3 loops=1)
                 Index Cond: ((name)::text = 'Dreux'::text)
                 Buffers: shared hit=5
           ->  Nested Loop  (cost=3.73..97.72 rows=21 width=62) (actual time=0.028..0.606 rows=372 loops=5)
                 Buffers: shared hit=2530
                 ->  WorkTable Scan on sssp_time st_1  (cost=0.00..0.50 rows=7 width=254) (actual time=0.022..0.032 rows=78 loops=5)
                       Filter: (array_length(path, 1) < 5)
                       Rows Removed by Filter: 294
                 ->  Bitmap Heap Scan on connections c  (cost=3.73..13.84 rows=3 width=56) (actual time=0.003..0.005 rows=5 loops=391)
                       Recheck Cond: ((gare1_id)::text = (st_1.current_id)::text)
                       Filter: ((gare2_id)::text <> ALL ((st_1.path)::text[]))
                       Rows Removed by Filter: 2
                       Heap Blocks: exact=1748
                       Buffers: shared hit=2530
                       ->  Bitmap Index Scan on idx_connections_gare1  (cost=0.00..3.73 rows=3 width=0) (actual time=0.001..0.001 rows=7 loops=391)
                             Index Cond: ((gare1_id)::text = (st_1.current_id)::text)
                             Buffers: shared hit=782
   ->  Unique  (cost=15.10..526.65 rows=200 width=239) (actual time=5.395..7.650 rows=20 loops=1)
         Buffers: shared hit=4661
         ->  Incremental Sort  (cost=15.10..526.12 rows=212 width=239) (actual time=5.393..7.615 rows=539 loops=1)
               Sort Key: st.current_id, st.travel_time
               Presorted Key: st.current_id
               Full-sort Groups: 9  Sort Method: quicksort  Average Memory: 26kB  Peak Memory: 26kB
               Pre-sorted Groups: 10  Sort Method: quicksort  Average Memory: 30kB  Peak Memory: 30kB
               Buffers: shared hit=4661
               ->  Merge Join  (cost=12.71..516.58 rows=212 width=239) (actual time=5.153..7.394 rows=607 loops=1)
                     Merge Cond: ((s.id)::text = (st.current_id)::text)
                     Buffers: shared hit=4661
                     ->  Index Scan using stations_pkey on stations s  (cost=0.28..487.27 rows=5478 width=40) (actual time=0.019..1.758 rows=4828 loops=1)
                           Buffers: shared hit=2126
                     ->  Sort  (cost=12.43..12.96 rows=212 width=222) (actual time=4.984..5.012 rows=607 loops=1)
                           Sort Key: st.current_id
                           Sort Method: quicksort  Memory: 157kB
                           Buffers: shared hit=2535
                           ->  CTE Scan on sssp_time st  (cost=0.00..4.24 rows=212 width=222) (actual time=0.016..4.532 rows=1862 loops=1)
                                 Buffers: shared hit=2535
 Planning Time: 0.494 ms
 Execution Time: 7.831 ms
(43 rows)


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

                                                                          QUERY PLAN
---------------------------------------------------------------------------------------------------------------------------------------------------------------
 Limit  (cost=1183.79..1183.91 rows=1 width=68) (actual time=1.271..1.273 rows=1 loops=1)
   Buffers: shared hit=88 read=1
   CTE random_walk
     ->  Recursive Union  (cost=0.28..1029.00 rows=72 width=62) (actual time=1.012..1.154 rows=11 loops=1)
           Buffers: shared hit=55 read=1
           ->  Index Scan using idx_stations_name on stations s_start  (cost=0.28..11.28 rows=2 width=59) (actual time=1.009..1.013 rows=3 loops=1)
                 Index Cond: ((name)::text = 'La Verrière'::text)
                 Buffers: shared hit=4 read=1
           ->  Nested Loop  (cost=14.44..101.70 rows=7 width=62) (actual time=0.014..0.015 rows=1 loops=9)
                 Buffers: shared hit=51
                 ->  WorkTable Scan on random_walk rw_1  (cost=0.00..0.45 rows=7 width=254) (actual time=0.000..0.000 rows=1 loops=9)
                       Filter: (depth < 8)
                       Rows Removed by Filter: 0
                 ->  Limit  (cost=14.44..14.44 rows=1 width=252) (actual time=0.012..0.012 rows=1 loops=10)
                       Buffers: shared hit=51
                       ->  Sort  (cost=14.44..14.44 rows=3 width=252) (actual time=0.012..0.012 rows=1 loops=10)
                             Sort Key: (random())
                             Sort Method: top-N heapsort  Memory: 25kB
                             Buffers: shared hit=51
                             ->  Bitmap Heap Scan on connections c  (cost=4.30..14.42 rows=3 width=252) (actual time=0.008..0.010 rows=2 loops=10)
                                   Recheck Cond: ((gare1_id)::text = (rw_1.current_id)::text)
                                   Filter: ((gare2_id)::text <> ALL ((rw_1.path_nodes)::text[]))
                                   Rows Removed by Filter: 1
                                   Heap Blocks: exact=31
                                   Buffers: shared hit=51
                                   ->  Bitmap Index Scan on idx_connections_gare1  (cost=0.00..4.30 rows=3 width=0) (actual time=0.002..0.002 rows=4 loops=10)
                                         Index Cond: ((gare1_id)::text = (rw_1.current_id)::text)
                                         Buffers: shared hit=20
   ->  GroupAggregate  (cost=154.80..162.90 rows=72 width=68) (actual time=1.271..1.271 rows=1 loops=1)
         Group Key: rw.path_nodes, rw.depth
         Buffers: shared hit=88 read=1
         ->  Sort  (cost=154.80..156.60 rows=720 width=61) (actual time=1.264..1.265 rows=2 loops=1)
               Sort Key: rw.path_nodes, rw.depth, u.idx
               Sort Method: quicksort  Memory: 38kB
               Buffers: shared hit=88 read=1
               ->  Nested Loop  (cost=0.29..120.63 rows=720 width=61) (actual time=1.035..1.235 rows=47 loops=1)
                     Buffers: shared hit=88 read=1
                     ->  Nested Loop  (cost=0.00..15.84 rows=720 width=76) (actual time=1.024..1.186 rows=47 loops=1)
                           Buffers: shared hit=55 read=1
                           ->  CTE Scan on random_walk rw  (cost=0.00..1.44 rows=72 width=36) (actual time=1.014..1.159 rows=11 loops=1)
                                 Buffers: shared hit=55 read=1
                           ->  Function Scan on unnest u  (cost=0.00..0.10 rows=10 width=40) (actual time=0.001..0.001 rows=4 loops=11)
                     ->  Memoize  (cost=0.29..7.91 rows=1 width=40) (actual time=0.001..0.001 rows=1 loops=47)
                           Cache Key: u.node_id
                           Cache Mode: logical
                           Hits: 36  Misses: 11  Evictions: 0  Overflows: 0  Memory Usage: 2kB
                           Buffers: shared hit=33
                           ->  Index Scan using stations_pkey on stations s  (cost=0.28..7.90 rows=1 width=40) (actual time=0.002..0.002 rows=1 loops=11)
                                 Index Cond: ((id)::text = (u.node_id)::text)
                                 Buffers: shared hit=33
 Planning:
   Buffers: shared hit=5
 Planning Time: 0.351 ms
 Execution Time: 1.331 ms
(54 rows)