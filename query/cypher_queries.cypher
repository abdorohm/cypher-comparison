// Les chemins où from_seq est dans l'ordre croissant --> pas de boucles

CYPHER 25
MATCH p = (()-[c:CONNECTED_TO]->()){10}
WHERE allReduce(
  acc = {ok: true, last: null},
  r IN c |
    {ok: acc.ok AND (acc.last IS NULL OR acc.last < r.from_seq), 
     last: r.from_seq},
  acc.ok
)
RETURN [node IN nodes(p) | node.name] AS gares
LIMIT 20