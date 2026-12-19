#!/usr/bin/env python3
"""Generate a reproducible, chunked Bandra West city dataset from OpenStreetMap.

Coordinates are projected to UTM 43N and stored in metres relative to the
centre of the selected area. OSM data is © OpenStreetMap contributors (ODbL).
"""
from __future__ import annotations
import argparse, json, math, time
from pathlib import Path
import osmnx as ox
import requests
import pandas as pd
import geopandas as gpd
import trimesh
import numpy as np
import scipy  # Required by OSMnx graph simplification and geometry operations.
from shapely.geometry import box, Polygon, MultiPolygon, LineString, MultiLineString
from shapely.ops import transform, triangulate

CENTER_LAT = 19.0550
CENTER_LON = 72.8290
AREA_METRES = 1000
CHUNK_METRES = 200
CRS_METRIC = "EPSG:32643"


def clean_number(value, default=None):
    """Parse an OSM numeric tag, treating missing, NaN and infinite values as absent."""
    try:
        if value is None:
            return default
        if isinstance(value, (list, tuple)):
            if not value:
                return default
            value = value[0]
        number = float(str(value).split(";")[0].replace(" m", "").strip())
        return number if math.isfinite(number) else default
    except (TypeError, ValueError, OverflowError):
        return default


def polygon_parts(geom):
    if isinstance(geom, Polygon):
        return [geom]
    if isinstance(geom, MultiPolygon):
        return list(geom.geoms)
    return []


def line_parts(geom):
    if isinstance(geom, LineString):
        return [geom]
    if isinstance(geom, MultiLineString):
        return list(geom.geoms)
    return []


def local_xy(x, y, origin_x, origin_y):
    return [round(x - origin_x, 2), round(-(y - origin_y), 2)]



def add_box_on_edge(scene, a, b, y, width, height, depth, color, offset=0.0, along=0.5):
    a = np.asarray(a, dtype=float)
    b = np.asarray(b, dtype=float)
    direction = b - a
    length = float(np.linalg.norm(direction))
    if length < 0.05:
        return
    tangent = direction / length
    normal = np.array([-tangent[1], tangent[0]])
    centre = a + (b - a) * along + normal * offset
    mesh = trimesh.creation.box(extents=[min(width, length * 0.78), height, depth])
    matrix = np.eye(4)
    matrix[:3, 0] = [tangent[0], 0.0, tangent[1]]
    matrix[:3, 1] = [0.0, 1.0, 0.0]
    matrix[:3, 2] = [normal[0], 0.0, normal[1]]
    matrix[:3, 3] = [centre[0], y, centre[1]]
    mesh.apply_transform(matrix)
    mesh.visual.face_colors = color
    scene.add_geometry(mesh)


def add_detailed_building(scene, building, index):
    polygon = Polygon(building["footprint"])
    if not polygon.is_valid:
        polygon = polygon.buffer(0)
    if polygon.is_empty or polygon.area < 12:
        return
    height = float(building["height"])
    coords = list(polygon.exterior.coords)[:-1]
    wall_color = ([174,157,132,255] if index % 4 == 0 else
                  [146,157,163,255] if index % 4 == 1 else
                  [190,181,160,255] if index % 4 == 2 else [132,145,148,255])
    vertices, faces = [], []
    for i, point in enumerate(coords):
        nxt = coords[(i+1) % len(coords)]
        start = len(vertices)
        vertices.extend([[point[0],0,point[1]],[nxt[0],0,nxt[1]],
                         [nxt[0],height,nxt[1]],[point[0],height,point[1]]])
        faces.extend([[start,start+1,start+2],[start,start+2,start+3]])
    walls = trimesh.Trimesh(vertices=np.asarray(vertices), faces=np.asarray(faces), process=False)
    walls.visual.face_colors = wall_color
    scene.add_geometry(walls)
    roof_vertices, roof_faces = [], []
    for tri in triangulate(polygon):
        if not polygon.covers(tri.representative_point()):
            continue
        start = len(roof_vertices)
        roof_vertices.extend([[p[0],height,p[1]] for p in list(tri.exterior.coords)[:3]])
        roof_faces.append([start,start+1,start+2])
    if roof_vertices:
        roof = trimesh.Trimesh(vertices=np.asarray(roof_vertices), faces=np.asarray(roof_faces), process=False)
        roof.visual.face_colors = [wall_color[0]-12,wall_color[1]-10,wall_color[2]-8,255]
        scene.add_geometry(roof)
    floors = max(1,min(30,int(building.get("levels",max(1,round(height/3.1))))))
    for edge_index, point in enumerate(coords):
        nxt = coords[(edge_index+1) % len(coords)]
        edge_len = math.dist(point,nxt)
        count = max(1,min(12,int(edge_len/3.0)))
        for floor in range(floors):
            y = 1.25 + floor*(height/floors)
            if y+1.0 >= height:
                continue
            for window in range(count):
                t = (window+0.5)/count
                centre = [point[0]+(nxt[0]-point[0])*t,point[1]+(nxt[1]-point[1])*t]
                add_box_on_edge(scene,point,nxt,y,min(1.25,edge_len/count*0.58),
                    1.05,0.10,[35,65,78,255],0.045,t)
            if floor > 0 and floor % 2 == 0 and edge_len > 7:
                add_box_on_edge(scene,point,nxt,y-0.48,edge_len*0.88,0.12,0.32,
                    [205,197,180,255],0.10)


OVERPASS_ENDPOINTS = [
    "https://overpass-api.de/api",
    "https://overpass.kumi.systems/api",
    "https://overpass.private.coffee/api",
    "https://overpass.nchc.org.tw/api",
]

def overpass_with_retry(operation, description):
    """Run an OSMnx Overpass query with mirror failover and exponential backoff."""
    ox.settings.requests_timeout = 180
    ox.settings.overpass_rate_limit = False
    last_error = None
    attempt = 0
    for endpoint in OVERPASS_ENDPOINTS:
        ox.settings.overpass_url = endpoint
        for mirror_attempt in range(2):
            attempt += 1
            try:
                print(f"{description}: attempt {attempt} via {endpoint}", flush=True)
                return operation()
            except Exception as exc:
                last_error = exc
                wait = min(6 * (2 ** (attempt - 1)), 30)
                print(f"{description} failed via {endpoint}: {exc}. Retrying in {wait}s.", flush=True)
                time.sleep(wait)
    raise RuntimeError(
        f"{description} failed on all configured Overpass attempts. "
        "Re-run the workflow later; public Overpass services may be busy."
    ) from last_error

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", default="assets/cities/bandra_west")
    parser.add_argument("--area", type=int, default=AREA_METRES)
    parser.add_argument("--chunk", type=int, default=CHUNK_METRES)
    args = parser.parse_args()
    out = Path(args.output)
    chunks_dir = out / "chunks"
    chunks_dir.mkdir(parents=True, exist_ok=True)

    ox.settings.use_cache = True
    ox.settings.log_console = True
    point = ox.projection.project_gdf(
        ox.geocode_to_gdf("Bandra West, Mumbai, Maharashtra, India"), to_crs=CRS_METRIC
    )
    center = point.geometry.iloc[0].centroid
    half = args.area / 2
    bounds = box(center.x-half, center.y-half, center.x+half, center.y+half)
    # Convert the projected square bounds to WGS84 for OSM queries.
    import pyproj
    to_wgs = pyproj.Transformer.from_crs(CRS_METRIC, "EPSG:4326", always_xy=True)
    west_lon, south_lat = to_wgs.transform(bounds.bounds[0], bounds.bounds[1])
    east_lon, north_lat = to_wgs.transform(bounds.bounds[2], bounds.bounds[3])
    bbox_wgs = (west_lon, south_lat, east_lon, north_lat)
    actual_center_lon, actual_center_lat = to_wgs.transform(center.x, center.y)

    print("Downloading OSM driving network...")
    graph = overpass_with_retry(
        lambda: ox.graph_from_bbox(bbox=bbox_wgs, network_type="drive", simplify=True, retain_all=False),
        "Downloading driving network",
    )
    edges = ox.graph_to_gdfs(graph, nodes=False, edges=True).to_crs(CRS_METRIC)
    print("Downloading OSM building, park and path features...")
    tags = {
        "building": True,
        "leisure": ["park", "garden", "playground", "pitch"],
        "landuse": ["grass", "recreation_ground", "forest"],
        "natural": ["water", "wood"],
        "highway": ["footway", "pedestrian", "path", "steps"],
        "waterway": True,
    }
    # A single 1 km Overpass feature query can time out even when the road
    # query succeeds. Fetch four smaller 500 m tiles independently so a
    # transient timeout does not discard the entire city's building dataset.
    feature_frames = []
    tile_count = 2
    tile_size = args.area / tile_count
    for tile_x in range(tile_count):
        for tile_y in range(tile_count):
            min_x = bounds.bounds[0] + tile_x * tile_size
            min_y = bounds.bounds[1] + tile_y * tile_size
            max_x = min_x + tile_size
            max_y = min_y + tile_size
            tile_west, tile_south = to_wgs.transform(min_x, min_y)
            tile_east, tile_north = to_wgs.transform(max_x, max_y)
            tile_bbox = (tile_west, tile_south, tile_east, tile_north)
            description = (
                f"Downloading building/land tile {tile_x + 1},{tile_y + 1}"
                f" of {tile_count * tile_count}"
            )
            tile_features = overpass_with_retry(
                lambda bbox=tile_bbox: ox.features_from_bbox(bbox=bbox, tags=tags),
                description,
            ).to_crs(CRS_METRIC)
            if not tile_features.empty:
                feature_frames.append(tile_features)

    if not feature_frames:
        raise RuntimeError("OpenStreetMap returned no building or land features for Bandra West.")
    # Ways and relations touching tile borders may be returned more than once.
    features = gpd.GeoDataFrame(
        pd.concat(feature_frames, axis=0),
        geometry="geometry",
        crs=CRS_METRIC,
    )
    features = features[~features.index.duplicated(keep="first")]
    features = features[features.geometry.intersects(bounds)]

    chunks = {}
    def bucket(x, z):
        ix = math.floor((x + half) / args.chunk)
        iz = math.floor((z + half) / args.chunk)
        ix = max(0, min(math.ceil(args.area/args.chunk)-1, ix))
        iz = max(0, min(math.ceil(args.area/args.chunk)-1, iz))
        key = f"{ix}_{iz}"
        if key not in chunks:
            chunks[key] = {"roads": [], "buildings": [], "greens": [], "paths": []}
        return chunks[key]

    road_map = []
    for _, row in edges.iterrows():
        geom = row.geometry
        if geom is None:
            continue
        coords = []
        for line in line_parts(geom):
            coords.extend(local_xy(x, y, center.x, center.y) for x, y in line.coords)
        if len(coords) < 2:
            continue
        highway = str(row.get("highway", "residential"))
        width = clean_number(row.get("width"), None)
        if width is None:
            width = 7.0 if highway in ("primary", "secondary", "tertiary") else 4.5
        item = {"points": coords, "width": round(max(2.5, min(width, 28.0)), 2), "kind": highway}
        mx = sum(p[0] for p in coords) / len(coords)
        mz = sum(p[1] for p in coords) / len(coords)
        bucket(mx, mz)["roads"].append(item)
        road_map.append(item)

    building_count = 0
    green_count = 0
    for _, row in features.iterrows():
        geom = row.geometry.intersection(bounds)
        if geom.is_empty:
            continue
        tags_row = row
        is_building = tags_row.get("building") not in (None, False, "no")
        if is_building:
            for poly in polygon_parts(geom):
                if poly.area < 18:
                    continue
                ring = [local_xy(x, y, center.x, center.y) for x, y in list(poly.exterior.coords)[:-1]]
                if len(ring) < 3:
                    continue
                levels = clean_number(tags_row.get("building:levels"), None)
                height = clean_number(tags_row.get("height"), None)
                # OSM tags can be absent, malformed, NaN, infinite or non-positive.
                if levels is not None and levels <= 0:
                    levels = None
                if height is not None and height <= 0:
                    height = None
                if height is None:
                    height = (levels * 3.1) if levels is not None else 9.3
                height = max(3.0, min(height, 100.0))
                safe_levels = max(1, min(30, round(levels))) if levels is not None else max(1, round(height/3.1))
                item = {"footprint": ring, "height": round(height, 1),
                        "levels": safe_levels,
                        "kind": str(tags_row.get("building", "yes"))}
                cx, cy = poly.centroid.x-center.x, -(poly.centroid.y-center.y)
                bucket(cx, cy)["buildings"].append(item)
                building_count += 1
        else:
            category = str(tags_row.get("leisure") or tags_row.get("landuse") or tags_row.get("natural") or tags_row.get("waterway") or "")
            target_key = "greens" if any(k in category for k in ("park","garden","grass","forest","recreation","wood","water")) else "paths"
            for poly in polygon_parts(geom):
                if poly.area < 12:
                    continue
                ring = [local_xy(x, y, center.x, center.y) for x, y in list(poly.exterior.coords)[:-1]]
                if len(ring) >= 3:
                    bucket(poly.centroid.x-center.x, -(poly.centroid.y-center.y))[target_key].append({"footprint": ring, "kind": category})
                    green_count += target_key == "greens"

    manifest = {
        "name": "Bandra West, Mumbai",
        "source": "OpenStreetMap",
        "attribution": "© OpenStreetMap contributors",
        "license": "Open Database License (ODbL)",
        "crs": CRS_METRIC,
        "center": {"lat": round(actual_center_lat, 7), "lon": round(actual_center_lon, 7)},
        "area_metres": args.area,
        "chunk_metres": args.chunk,
        "chunk_count": len(chunks),
        "building_count": building_count,
        "road_segment_count": len(road_map),
        "green_feature_count": green_count,
        "bounds_local": [-half, -half, half, half],
        "format_version": 1
    }
    (out / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    (out / "map_data.json").write_text(json.dumps({"manifest": manifest, "roads": road_map}, separators=(",", ":")), encoding="utf-8")
    for old in chunks_dir.glob("*.json"):
        old.unlink()
    for old in chunks_dir.glob("*.glb"):
        old.unlink()
    for key, data in chunks.items():
        (chunks_dir / f"{key}.json").write_text(json.dumps(data, separators=(",", ":")), encoding="utf-8")
        scene = trimesh.Scene()
        for index, building in enumerate(data["buildings"]):
            add_detailed_building(scene, building, index)
        if len(scene.geometry):
            merged = trimesh.util.concatenate(tuple(scene.geometry.values()))
            merged.export(chunks_dir / f"{key}.glb", file_type="glb")
    print(f"Generated {building_count} buildings, {len(road_map)} road segments and {len(chunks)} chunks in {out}")


if __name__ == "__main__":
    main()
