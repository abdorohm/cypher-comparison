# %%
# Cell: Import libraries
import pandas as pd

# %%
# Cell: Charger les fichiers GTFS nécessaires
# `stop_times.txt` contient les horaires (arrival/departure) par `trip_id`.
st_df = pd.read_csv('stop_times.txt')
# `routes.txt` contient les métadonnées des lignes
r_df = pd.read_csv('routes.txt')
# `stops.txt` contient les gares et leurs coordonnées
s_df = pd.read_csv('stops.txt')

# `trips.txt` mappe `trip_id` -> `route_id`. Nécessaire si vous voulez
# associer chaque arrêt à sa `route_id`. Conserver si utile, sinon supprimer.
t_df = pd.read_csv('trips.txt')

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `trips` omis en mode script

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `stop_times` omis en mode script

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `stops` omis en mode script

# %%
# Cell: Joindre `stop_times` et `stops` pour ajouter nom et coordonnées
new_stdf = st_df.merge(
    s_df[['stop_id', 'stop_name', 'stop_lat', 'stop_lon']],
    on='stop_id',
    how='left'
)

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `new_stdf` omis en mode script

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `routes` omis en mode script

# %%
# %%
# Cell: Joindre `trips` et `routes` pour obtenir `route_id` et métadonnées par trip
new_tdf = t_df.merge(
    r_df[['route_id', 'route_long_name']],
    on='route_id',
    how='left'
)

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `new_tdf` omis en mode script

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `new_stdf` omis en mode script

# %%
# Cell: Filtrer les colonnes essentielles de `new_stdf`
new_stdf = new_stdf[['trip_id', 'arrival_time', 'departure_time', 'stop_id', 'stop_sequence', 'stop_name', 'stop_lat', 'stop_lon']]

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `new_stdf` omis en mode script

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `new_tdf` omis en mode script

# %%
# Cell: Ajouter les informations de `trips/routes` (route_id, headsign, direction)
new_stdf = new_stdf.merge(
    new_tdf[['route_id', 'trip_id', 'trip_headsign', 'trip_short_name', 'route_long_name', 'direction_id']],
    on='trip_id',
    how='left'
)

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `new_stdf` après merge omis

# %%
# Cell: Convertir les colonnes `arrival_time` et `departure_time` en `timedelta`
new_stdf['arrival_time'] = pd.to_timedelta(new_stdf['arrival_time'])
new_stdf['departure_time'] = pd.to_timedelta(new_stdf['departure_time'])

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu des conversions de temps omis

# %%
# %%
# Cell: Trier les arrêts par `trip_id` puis `stop_sequence` (non-inplace)
new_stdf.sort_values(['trip_id', 'stop_sequence'])

# %%
# %%
# Cell: Calculer l'arrêt suivant et convertir les temps en secondes
new_stdf['next_stop_id'] = new_stdf.groupby('trip_id')['stop_id'].shift(-1)
new_stdf['next_arrival'] = new_stdf.groupby('trip_id')['arrival_time'].shift(-1)

# Conversion en secondes (utilisées pour calculs agrégés)
new_stdf['dep_sec'] = new_stdf['departure_time'].dt.total_seconds()
new_stdf['arr_next_sec'] = new_stdf['next_arrival'].dt.total_seconds()

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `new_stdf` omis

# %%
# %%
# Cell: Calculer la durée entre l'arrivée courante et l'arrivée suivante (en minutes)
new_stdf['duration_min'] = (
    (new_stdf['next_arrival'] - new_stdf['arrival_time'])
    .dt.total_seconds() / 60
)

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu de durées omis

# %%
# %%
# Cell: Exemple de filtre par nom de station (exécuté uniquement si nécessaire)
# port_royal = new_stdf[new_stdf['stop_name'] == 'Port Royal']

# %%
# %%
# Cell: Agrégation des connexions station->station par ligne
connections = (
    new_stdf.dropna(subset=['next_stop_id'])
        .groupby(['stop_id', 'next_stop_id', 'route_id'])
        .agg(
            avg_duration_min=('duration_min', 'mean'),
            avg_dep_sec=('dep_sec', 'mean'),
            avg_arr_sec=('arr_next_sec', 'mean'),
        )
        .reset_index()
)

# %%
# %%
# Cell: (aperçu interactif supprimé) — aperçu des connexions omis

# %%
import numpy as np

connections = connections.merge(
    s_df[['stop_id', 'stop_name', 'stop_lat', 'stop_lon']],
    left_on='stop_id',
    right_on='stop_id',
    how='left'
).rename(columns={'stop_name': 'from_stop_name', 'stop_lat': 'from_lat', 'stop_lon': 'from_lon'})

connections = connections.merge(
    s_df[['stop_id', 'stop_name', 'stop_lat', 'stop_lon']].rename(columns={'stop_id': 'next_stop_id', 'stop_name':'to_stop_name', 'stop_lat':'to_lat', 'stop_lon':'to_lon'}),
    on='next_stop_id',
    how='left'
)

connections = connections.merge(
    r_df[['route_id', 'route_short_name']],
    on='route_id',
    how='left'
).rename(columns={'route_short_name': 'route_name'})

def haversine(lat1, lon1, lat2, lon2):
    R = 6371.0
    phi1 = np.radians(lat1)
    phi2 = np.radians(lat2)
    dphi = np.radians(lat2 - lat1)
    dlambda = np.radians(lon2 - lon1)
    a = np.sin(dphi / 2) ** 2 + np.cos(phi1) * np.cos(phi2) * np.sin(dlambda / 2) ** 2
    return R * 2 * np.arctan2(np.sqrt(a), np.sqrt(1 - a))

connections['distance_km'] = haversine(connections['from_lat'], connections['from_lon'], connections['to_lat'], connections['to_lon'])

# connections.head()

# %%
# Export connections as id_gare1,id_gare2,id_ligne,distance,travel_time,departure_time,arrival_time
connections_export = connections[['stop_id', 'next_stop_id', 'route_id', 'distance_km', 'avg_duration_min', 'avg_dep_sec', 'avg_arr_sec']].copy()
# convert seconds -> HH:MM:SS strings for Neo4j import
connections_export['departure_time'] = pd.to_timedelta(connections_export['avg_dep_sec'], unit='s').astype(str).str.split('.').str[0]
connections_export['arrival_time'] = pd.to_timedelta(connections_export['avg_arr_sec'], unit='s').astype(str).str.split('.').str[0]
# also keep integer seconds columns
connections_export['departure_sec'] = connections_export['avg_dep_sec'].apply(lambda x: int(x) if pd.notnull(x) else '')
connections_export['arrival_sec'] = connections_export['avg_arr_sec'].apply(lambda x: int(x) if pd.notnull(x) else '')
connections_export = connections_export.rename(columns={
    'stop_id': 'id_gare1',
    'next_stop_id': 'id_gare2',
    'route_id': 'id_ligne',
    'distance_km': 'distance',
    'avg_duration_min': 'travel_time'
})
# Reorder columns and save
connections_export = connections_export[['id_gare1','id_gare2','id_ligne','distance','travel_time','departure_time','arrival_time','departure_sec','arrival_sec']]
connections_export.to_csv('connections.csv', index=False)
# %%
# Cell: (aperçu interactif supprimé) — aperçu de l'export `connections_export` omis

# %%
# Générer toutes les paires station -> ligne à partir de new_stdf
# On normalise les stop_id pour gérer les préfixes (ex: IDFM:71106 vs 71106)
stop_routes = new_stdf[['stop_id', 'route_id']].dropna().drop_duplicates().copy()
stop_routes['stop_norm'] = stop_routes['stop_id'].astype(str).str.split(':').str[-1]
s_norm = s_df[['stop_id','stop_name']].copy()
s_norm['stop_norm'] = s_norm['stop_id'].astype(str).str.split(':').str[-1]
pairs = stop_routes.merge(s_norm[['stop_norm','stop_id','stop_name']], on='stop_norm', how='left')
# 'stop_id_x' = original value from new_stdf, 'stop_id_y' = canonical value from stops.txt when found
pairs['id_gare'] = pairs['stop_id_y'].fillna(pairs['stop_id_x'])
pairs = pairs[['id_gare','route_id','stop_name']].drop_duplicates()
pairs = pairs.rename(columns={'route_id': 'id_ligne'})
# sauvegarder toutes les liaisons station->ligne
pairs.to_csv('correspondances.csv', index=False)
# %%
# Cell: (aperçu interactif supprimé) — aperçu de `pairs` omis

# %%



