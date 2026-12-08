"""A tiny reader for BINARY FBX files (pure Python, no Blender needed).

Why: Blender can re-import its own FBX, but Blender quietly corrects the file's
unit scale and axis settings while importing, so a re-import can look perfect
while Roblox (which reads the raw numbers) sees a 100x bigger, rotated rig.
This reads the raw numbers, the way Roblox's importer sees them.

  nodes = read_fbx("file.fbx")        # list of Node
  summary = summarise(nodes)          # dict, see below
"""

import struct
import zlib


class Node:
	def __init__(self, name, props, children):
		self.name, self.props, self.children = name, props, children

	def find(self, name):
		return [c for c in self.children if c.name == name]


def _read_property(data, pos):
	kind = chr(data[pos])
	pos += 1
	if kind in "YCIFDL":
		fmt = {"Y": "<h", "C": "<?", "I": "<i", "F": "<f", "D": "<d", "L": "<q"}[kind]
		size = struct.calcsize(fmt)
		return struct.unpack_from(fmt, data, pos)[0], pos + size
	if kind in "fdlib":
		length, encoding, compressed = struct.unpack_from("<III", data, pos)
		pos += 12
		raw = data[pos : pos + compressed]
		pos += compressed
		if encoding == 1:
			raw = zlib.decompress(raw)
		fmt = {"f": "f", "d": "d", "l": "q", "i": "i", "b": "?"}[kind]
		return list(struct.unpack(f"<{length}{fmt}", raw)), pos
	if kind in "SR":
		(length,) = struct.unpack_from("<I", data, pos)
		pos += 4
		raw = data[pos : pos + length]
		pos += length
		return (raw.decode("utf-8", "replace") if kind == "S" else raw), pos
	raise ValueError(f"unknown FBX property type {kind!r}")


def _read_nodes(data, pos, end, wide):
	nodes = []
	head = 24 if wide else 12
	while pos < end:
		if wide:
			node_end, count, _list_len = struct.unpack_from("<QQQ", data, pos)
		else:
			node_end, count, _list_len = struct.unpack_from("<III", data, pos)
		if node_end == 0:
			return nodes, pos + head + 1
		name_len = data[pos + head]
		name = data[pos + head + 1 : pos + head + 1 + name_len].decode("utf-8", "replace")
		cursor = pos + head + 1 + name_len
		props = []
		for _ in range(count):
			value, cursor = _read_property(data, cursor)
			props.append(value)
		children = []
		if cursor < node_end:
			children, _ = _read_nodes(data, cursor, node_end, wide)
		nodes.append(Node(name, props, children))
		pos = node_end
	return nodes, pos


def read_fbx(path):
	with open(path, "rb") as handle:
		data = handle.read()
	if not data.startswith(b"Kaydara FBX Binary"):
		raise ValueError("not a binary FBX file")
	(version,) = struct.unpack_from("<I", data, 23)
	nodes, _ = _read_nodes(data, 27, len(data), version >= 7500)
	return nodes


def _props70(node):
	"""{property name: [values]} from a Model's Properties70 block."""
	result = {}
	for block in node.find("Properties70"):
		for p in block.find("P"):
			result[p.props[0]] = p.props[4:]
	return result


def summarise(nodes):
	"""What matters for Roblox: unit scale, the node tree and each node's
	local transform, and the raw animated translation values.

	Returns {"unit_scale": float, "up_axis": int, "models": {id: dict},
	"parents": {child id: parent id (0 = scene root)}, "translation_keys": {model name: [max abs value]}}"""
	top = {n.name: n for n in nodes}
	settings = {}
	for p in top["GlobalSettings"].find("Properties70")[0].find("P"):
		settings[p.props[0]] = p.props[4] if len(p.props) > 4 else None
	models = {}
	for node in top["Objects"].find("Model"):
		name = node.props[1].split("\x00")[0]
		props = _props70(node)
		models[node.props[0]] = {
			"name": name,
			"type": node.props[2],
			"translation": tuple(props.get("Lcl Translation", (0, 0, 0))),
			"rotation": tuple(props.get("Lcl Rotation", (0, 0, 0))),
			"scaling": tuple(props.get("Lcl Scaling", (1, 1, 1))),
			"pre_rotation": tuple(props.get("PreRotation", (0, 0, 0))),
		}
	parents = {}
	curve_nodes = {}  # AnimationCurveNode id -> (model id, property)
	for node in top["Objects"].find("AnimationCurveNode"):
		curve_nodes[node.props[0]] = None
	curves = {node.props[0]: node for node in top["Objects"].find("AnimationCurve")}
	node_curves = {}  # curve node id -> [curve ids]
	for c in top["Connections"].find("C"):
		kind, child, parent = c.props[0], c.props[1], c.props[2]
		if kind == "OO" and child in models:
			parents[child] = parent if parent in models else 0
		elif kind == "OP" and child in curve_nodes and parent in models:
			curve_nodes[child] = (parent, c.props[3])
		elif kind == "OP" and child in curves:
			node_curves.setdefault(parent, []).append(child)
	translation_peak = {}
	for node_id, target in curve_nodes.items():
		if not target or not target[1].startswith("Lcl Translation"):
			continue
		peak = 0.0
		for curve_id in node_curves.get(node_id, []):
			values = curves[curve_id].find("KeyValueFloat")
			if values:
				peak = max([peak] + [abs(v) for v in values[0].props[0]])
		translation_peak[models[target[0]]["name"]] = peak
	return {
		"unit_scale": settings.get("UnitScaleFactor"),
		"up_axis": settings.get("UpAxis"),
		"models": models,
		"parents": parents,
		"translation_peak": translation_peak,
	}
