#!/usr/bin/env python3
"""Generate a reproducible, chunked Bandra West city dataset from OpenStreetMap.

Coordinates are projected to UTM 43N and stored in metres relative to the
centre of the selected area. OSM data is © OpenStreetMap contributors (ODbL).
"""
from __future__ import annotations
import argparse, json, math
from pathlib import Path
import osmnx as ox
from shapely.geometry import box, Polygon, MultiPolygon, LineString, MultiLineString
from shapely.ops import transform

CENTER_LAT = 19.0550
CENTER_LON = 72.8290
AREA_METRES = 1000
CHUNK_METRES = 200
CRS_METRIC = "EPSG:32643"


def clean_number(value, default=None):
    try:
        if value is None:
            return default
        if isinstance(value, (list, tuple)):
            value = value[0]
        return float(str(value).split(";")[0].replace(" m", "").strip())
    except (TypeError, ValueError):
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
    west, south, east, north = ox.utils_geo.bbox_from_point(
        (CENTER_LAT, CENTER_LON), dist=math.sqrt(2) * half, project_utm=True
    )
    # Use the projected area bounds converted back to WGS84 for OSM queries.
    import pyproj
    to_wgs = pyproj.Transformer.from_crs(CRS_METRIC, "EPSG:4326", always_xy=True)
    west_lon, south_lat = to_wgs.transform(bounds.bounds[0], bounds.bounds[1])
    east_lon, north_lat = to_wgs.transform(bounds.bounds[2], bounds.bounds[3])
    bbox_wgs = (west_lon, south_lat, east_lon, north_lat)

    print("Downloading OSM driving network...")
    graph = ox.graph_from_bbox(bbox=bbox_wgs, network_type="drive", simplify=True, retain_all=False)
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
    features = ox.features_from_bbox(bbox=bbox_wgs, tags=tags).to_crs(CRS_METRIC)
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
                if height is None:
                    height = (levels * 3.1) if levels else 9.3
                height = max(3.0, min(height, 100.0))
                item = {"footprint": ring, "height": round(height, 1),
                        "levels": int(levels) if levels else max(1, round(height/3.1)),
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
        "center": {"lat": CENTER_LAT, "lon": CENTER_LON},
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
    for key, data in chunks.items():
        (chunks_dir / f"{key}.json").write_text(json.dumps(data, separators=(",", ":")), encoding="utf-8")
    print(f"Generated {building_count} buildings, {len(road_map)} road segments and {len(chunks)} chunks in {out}")


if __name__ == "__main__":
    main()
