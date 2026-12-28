"""将当前 Blender 场景或选中对象导出为 hxmaker 场景与预制体。"""

from __future__ import annotations

import argparse
import base64
import json
import math
import os
import sys
import tempfile
from array import array
from pathlib import Path
from typing import Any

import bpy
from mathutils import Matrix, Vector


# 坐标从 Blender 的 Z 向上转换为引擎的 Y 向上，保持右手系。
BASIS: Matrix = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
INVERSE: Matrix = BASIS.transposed()


def srgb(linear: float) -> int:
    value: float = max(0.0, min(linear, 1.0))
    encoded: float = 12.92 * value if value <= 0.0031308 else 1.055 * value ** (1 / 2.4) - 0.055
    return round(encoded * 255)


def rgb(color: Any) -> int:
    return (srgb(color[0]) << 16) | (srgb(color[1]) << 8) | srgb(color[2])


def column_major(matrix: Matrix) -> list[float]:
    return [matrix[row][column] for column in range(4) for row in range(4)]


class Exporter:
    def __init__(self, prefab: bool) -> None:
        self._prefab: bool = prefab
        self._deps: Any = bpy.context.evaluated_depsgraph_get()
        self._nodes: list[dict] = [{"id": "root", "type": "node", "name": "根节点"}]
        self._materials: list[dict] = []
        self._textures: list[dict] = []
        self._geometries: list[dict] = []
        self._meshes: dict[int, list[tuple[int, int]]] = {}
        self._material_ids: dict[int, int] = {}
        self._image_ids: dict[tuple[int, str, str], int] = {}
        self._lights: list[dict] = []
        self._sun: dict | None = None
        self._interactions: list[dict] = []

    @staticmethod
    def _text(obj: Any, key: str, default: str = "") -> str:
        value: Any = obj.get(key, default)
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f"{obj.name} 的 {key} 必须为非空字符串")
        return value

    @staticmethod
    def _switch(obj: Any, key: str, default: bool) -> bool:
        value: Any = obj.get(key, default)
        if type(value) not in (int, bool) or value not in (0, 1):
            raise ValueError(f"{obj.name} 的 {key} 必须是布尔值或 0、1")
        return bool(value)

    @staticmethod
    def _xyz(obj: Any, key: str, default: Any) -> list[float]:
        value: Any = obj.get(key, default)
        if (isinstance(value, (str, bytes)) or not hasattr(value, "__len__") or len(value) != 3
                or any(type(v) not in (int, float) or not math.isfinite(v) for v in value)):
            raise ValueError(f"{obj.name} 的 {key} 必须包含三个有限数值")
        return [float(v) for v in value]

    def _interaction(self, obj: Any, current: Any, node: str) -> None:
        if "hx_collider" not in obj and "hx_marker" not in obj:
            return
        if obj.type not in ("MESH", "EMPTY"):
            raise ValueError(f"{obj.name} 的交互配置仅支持网格和空物体")
        key: str = ""
        if "hx_collider" in obj:
            kind: str = self._text(obj, "hx_collider")
            if kind not in ("box", "ramp"):
                raise ValueError(f"{obj.name} 的 hx_collider 仅支持 box 或 ramp")
            key = self._text(obj, "hx_key", kind)
            layer: Any = obj.get("hx_layer", 1)
            if type(layer) is not int or not -(2**31) <= layer < 2**31 or layer == 0:
                raise ValueError(f"{obj.name} 的 hx_layer 必须是非零的 32 位有符号整数")
            # 局部尺寸不重复乘对象缩放。坡道原点在底面中心，高端朝 Blender 的负 Y。
            if obj.type == "EMPTY":
                extents: list[float] = [2 * current.empty_display_size] * 3
                center: list[float] = [0.0, 0.0, 0.0]
            else:
                axes: list = list(zip(*current.bound_box))
                extents = [max(axis) - min(axis) for axis in axes]
                center = [(min(axis) + max(axis)) / 2 for axis in axes]
            size: list[float] = self._xyz(obj, "hx_size", extents)
            if min(size) <= 0:
                raise ValueError(f"{obj.name} 缺少有效体积，请指定正的 hx_size")
            if kind == "ramp":
                center[2] -= size[2] * 0.5
            offset: list[float] = self._xyz(obj, "hx_offset", center)
            self._interactions.append(dict(node=node, key=key, kind=kind, layer=layer,
                                           trigger=self._switch(obj, "hx_trigger", False),
                                           enabled=self._switch(obj, "hx_enabled", True),
                                           size=[size[0], size[2], size[1]], offset=[offset[0], offset[2], -offset[1]]))
        if "hx_marker" in obj:
            marker: str = self._text(obj, "hx_marker")
            if marker == key:
                raise ValueError(f"{obj.name} 的导航标记与碰撞标识重复")
            point: list[float] = self._xyz(obj, "hx_marker_offset", (0, 0, 0))
            self._interactions.append(dict(node=node, key=marker, kind="marker",
                                           enabled=self._switch(obj, "hx_marker_enabled", True),
                                           offset=[point[0], point[2], -point[1]]))

    def _texture(self, node: Any) -> int:
        image: Any = node.image
        if not image or not image.has_data:
            if not image or not len(image.pixels):
                raise ValueError("基础色图片不可读")
        key: tuple[int, str, str] = (image.as_pointer(), node.extension, node.interpolation)
        if key in self._image_ids:
            return self._image_ids[key]
        width: int = image.size[0]
        height: int = image.size[1]
        samples: array = array("f", [0.0]) * (width * height * 4)
        image.pixels.foreach_get(samples)
        pixels: bytearray = bytearray(len(samples))
        for row in range(height):
            for column in range(width):
                source: int = ((height - 1 - row) * width + column) * 4
                offset: int = (row * width + column) * 4
                for channel in range(3):
                    pixels[offset + channel] = srgb(samples[source + channel])
                pixels[offset + 3] = round(255 * max(0.0, min(samples[source + 3], 1.0)))
        wrap: int = {"REPEAT": 10497, "MIRROR": 33648}.get(node.extension, 33071)
        linear: bool = node.interpolation != "Closest"
        index: int = len(self._textures)
        self._textures.append(dict(width=width, height=height, rgba=base64.b64encode(pixels).decode("ascii"),
                                   wrapU=wrap, wrapV=wrap, linear=linear, minFilter=9987 if linear else 9728))
        self._image_ids[key] = index
        return index

    def _material(self, material: Any) -> int:
        key: int = material.as_pointer() if material else 0
        if key in self._material_ids:
            return self._material_ids[key]
        data: dict = {"color": 0xEEEEEE}
        if material:
            data.update(color=rgb(material.diffuse_color), alpha=material.diffuse_color[3],
                        metallic=material.metallic, roughness=material.roughness)
            if material.node_tree and (bpy.app.version >= (5, 0, 0) or material.use_nodes):
                shader: Any = next((n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
                if shader:
                    base: Any = shader.inputs["Base Color"]
                    data.update(color=rgb(base.default_value), alpha=shader.inputs["Alpha"].default_value,
                                metallic=shader.inputs["Metallic"].default_value, roughness=shader.inputs["Roughness"].default_value)
                    if base.is_linked and base.links[0].from_node.type == "TEX_IMAGE":
                        data.update(color=0xFFFFFF, texture=self._texture(base.links[0].from_node),
                                    blendTextureAlpha=shader.inputs["Alpha"].is_linked)
        index: int = len(self._materials)
        self._material_ids[key] = index
        self._materials.append(data)
        return index

    def _geometry(self, original: Any, evaluated: Any) -> list[tuple[int, int]]:
        # 仅无修改器、无形态键的链接副本可安全共用求值后的几何。
        key: int = original.data.as_pointer() if not original.modifiers and not original.data.shape_keys else original.as_pointer()
        if key in self._meshes:
            return self._meshes[key]
        mesh: Any = evaluated.to_mesh()
        try:
            mesh.calc_loop_triangles()
            if hasattr(mesh, "calc_normals_split"):
                mesh.calc_normals_split()
            uv: Any = mesh.uv_layers.active
            corners: Any = getattr(mesh, "corner_normals", None)
            parts: dict[int, dict] = {}
            remaps: dict[int, dict[int, int]] = {}
            for triangle in mesh.loop_triangles:
                slot: int = triangle.material_index
                if slot not in parts:
                    parts[slot] = {"vertices": [], "normals": [], "indices": []}
                    if uv:
                        parts[slot]["uvs"] = []
                    remaps[slot] = {}
                part: dict = parts[slot]
                remap: dict[int, int] = remaps[slot]
                for corner in triangle.loops:
                    if corner not in remap:
                        loop: Any = mesh.loops[corner]
                        position: Vector = mesh.vertices[loop.vertex_index].co
                        normal: Vector = corners[corner].vector if corners is not None else loop.normal
                        remap[corner] = len(remap)
                        part["vertices"].extend((position.x, position.z, -position.y, 1.0))
                        part["normals"].extend((normal.x, normal.z, -normal.y))
                        if uv:
                            coord: Vector = uv.data[corner].uv
                            part["uvs"].extend((coord.x, 1.0 - coord.y))
                    part["indices"].append(remap[corner])
            entries: list[tuple[int, int]] = []
            for slot, geometry in parts.items():
                entries.append((slot, len(self._geometries)))
                self._geometries.append(geometry)
            self._meshes[key] = entries
            return entries
        finally:
            evaluated.to_mesh_clear()

    def _light(self, obj: Any) -> None:
        light: Any = obj.data
        matrix: Matrix = BASIS @ obj.matrix_world
        direction: list[float] = list((matrix.to_3x3() @ Vector((0, 0, -1))).normalized())
        if light.type == "SUN":
            if self._sun is not None:
                raise ValueError("当前场景格式只支持一盏方向光")
            self._sun = dict(color=rgb(light.color), intensity=light.energy, direction=direction)
        elif light.type in ("POINT", "SPOT"):
            if len(self._lights) >= 3:
                raise ValueError("当前场景格式最多支持三盏局部光源")
            data: dict = dict(position=list(matrix.translation), color=rgb(light.color),
                              intensity=light.energy / (4 * math.pi), range=light.cutoff_distance)
            if light.type == "SPOT":
                outer: float = math.degrees(light.spot_size) * 0.5
                data.update(direction=direction, outerAngle=outer, innerAngle=outer * (1 - light.spot_blend))
            self._lights.append(data)

    def export(self, selected: bool) -> dict:
        scene: Any = bpy.context.scene
        objects: list = sorted(bpy.context.selected_objects if selected else scene.objects, key=lambda obj: obj.name_full)
        if not objects:
            raise ValueError("没有可导出的对象")
        ids: dict = {obj: self._text(obj, "hx_id", "object/" + obj.name_full) for obj in objects}
        if len(set(ids.values())) != len(ids) or any(key == "root" or key.startswith("mesh/") for key in ids.values()):
            raise ValueError("节点标识重复或使用了保留的 root、mesh/，请检查 hx_id")
        evaluated: dict = {obj: obj.evaluated_get(self._deps) for obj in objects}
        # 相机局部视线已沿负 Z，只有几何节点需要同时转换局部基底。
        world: dict = {obj: BASIS @ evaluated[obj].matrix_world @ (Matrix.Identity(4) if obj.type == "CAMERA" else INVERSE)
                       for obj in objects}
        render: Any = scene.render
        aspect: float = (render.resolution_x * render.pixel_aspect_x) / (render.resolution_y * render.pixel_aspect_y)
        for obj in objects:
            current: Any = evaluated[obj]
            parent: Any = obj.parent
            local: Matrix = world[parent].inverted() @ world[obj] if parent in ids else world[obj]
            record: dict = dict(id=ids[obj], parent=ids.get(parent, "root"), type="node",
                                name=obj.name, matrix=column_major(local), visible=not obj.hide_render)
            self._nodes.append(record)
            self._interaction(obj, current, ids[obj])
            if obj.type == "MESH":
                for slot, geometry in self._geometry(obj, current):
                    material: Any = current.material_slots[slot].material if slot < len(current.material_slots) else None
                    self._nodes.append(dict(id="mesh/" + obj.name_full + "/" + str(slot), parent=ids[obj],
                                            type="mesh", name=obj.name, geometry=geometry, material=self._material(material)))
            elif obj.type == "CAMERA":
                camera: Any = current.data
                if camera.type not in ("PERSP", "ORTHO"):
                    raise ValueError("只支持透视和正交相机")
                horizontal: bool = camera.sensor_fit == "HORIZONTAL" or (camera.sensor_fit == "AUTO" and aspect >= 1)
                span: float = (camera.sensor_width if camera.sensor_fit != "VERTICAL" else camera.sensor_height)
                vertical: float = span / aspect if horizontal else span
                fov: float = math.degrees(2 * math.atan(vertical / (2 * camera.lens)))
                height: float = camera.ortho_scale / (aspect if horizontal else 1) if camera.type == "ORTHO" else 0
                record.update(type="camera", camera=dict(near=camera.clip_start, far=camera.clip_end,
                                                         fieldOfView=fov, orthographicHeight=height))
            elif obj.type == "LIGHT" and not self._prefab and not obj.hide_render:
                self._light(current)
        data: dict = dict(format="hxmaker.scene", version=1, kind="prefab" if self._prefab else "scene",
                          nodes=self._nodes, geometries=self._geometries, materials=self._materials, textures=self._textures)
        if self._interactions:
            data["interactions"] = self._interactions
        if not self._prefab:
            data.update(camera=ids.get(scene.camera), environment=dict(sun=self._sun, lights=self._lights))
        return data


def main() -> None:
    parser: argparse.ArgumentParser = argparse.ArgumentParser(description="导出 hxmaker 三维场景或预制体")
    parser.add_argument("output", type=Path, help="输出 JSON 文件")
    parser.add_argument("--prefab", action="store_true", help="输出可重复实例化的预制体")
    parser.add_argument("--selected", action="store_true", help="只导出选中的对象")
    args: argparse.Namespace = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    output: Path = args.output.resolve()
    if output.suffix.lower() != ".json":
        raise ValueError("输出文件需要使用 .json 扩展名")
    data: dict = Exporter(args.prefab).export(args.selected)
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=output.parent, delete=False) as stream:
        temporary: Path = Path(stream.name)
        try:
            json.dump(data, stream, ensure_ascii=False, allow_nan=False, separators=(",", ":"))
            stream.close()
            os.replace(temporary, output)
        finally:
            temporary.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
