# BDSpe-DM2

Projet de Bases de Données Spécialisées (2e partie) sur Neo4j.

Le projet a pour but de comparer Neo4j et PostgreSQL quant aux bases de données graphe, et également entre Cypher 5 et Cypher 25 quant à l'évolution des requêtes et plans d'exécution. 

Cela est illustré par le tracé des lignes de train en Île-de-France.

## Membres

Abdorohmang Mathaui Yves  \
Bu Eric

## Structure du dépôt

```bash
.
├── README.md
├── data
│   ├── connections.csv
│   ├── correspondances.csv
│   ├── routes.txt
│   ├── stop_times.txt
│   ├── stops.txt
│   ├── test.py
│   └── trips.txt
├── load_data
│   ├── data_loading.cypher
│   └── data_loading.sql
├── query
│   ├── cypher
│   │   ├── cypher_plans.md
│   │   └── cypher_queries.cypher
│   └── sql
│       ├── pg_plans.md
│       └── pg_queries.sql
├── rapport
│   ├── rapport.tex
│   └── rapport_bds_dm2.pdf
├── raw_data
│   ├── agency.txt
│   ├── calendar.txt
│   ├── calendar_dates.txt
│   ├── object_codes_extension.txt
│   ├── pathways.txt
│   ├── stop_extensions.txt
│   └── transfers.txt
└── schema_neo4j.png

8 directories, 24 files
```

## Installation

Pour pouvoir exploiter ce dépôt dans de bonnes conditions, il faut avoir PostgreSQL ainsi que Neo4j :

- Pour setup PostgreSQL :

Avoir installé PostgreSQL, un exemple de téléchargement est donné [ici](https://www.postgresql.org/download/)

Etre sur le nouvel emplacement pour postgres
```bash
sudo su postgres
```

Ouvrir un terminal psql
```bash
psql
```

Et ensuite se mettre dans le répertoire `/data` et faire
```bash
\i ../load_data/data_loading.sql
```
Pour charger les données contenues dans les csv dans la base de données postgres.

- Pour setup Neo4j :

Installer Neo4j Desktop [ici](https://neo4j.com/docs/desktop/current/installation/)

Puis copier-coller les données de `/data` (sauf test.py) dans le répertoire d'import de l'instance Neo4j.

Cela permettra de bien pouvoir effectuer les requêtes sur les deux SGBD.