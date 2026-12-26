package hx.render3d;

import hx.display3d.Mesh3D;
import hx.display3d.Node3D;
import hx.material3d.Material3D;

/** 资产级布局只记录索引，不引用运行时角色。布局本身也是共享 GPU 缓冲的键。 */
class SkinBatchLayout3D {
	public var indices(default, null):Array<Int> = [];
	public var slots(default, null):Array<Int> = [];
	/** 每个网格的起始绘制元素，索引与展开路径共用同一顺序。 */
	public var offsets(default, null):Array<Int> = [0];
	public var sections(default, null):Array<SkinBatchLayout3D> = [];
	public var vertexCount(default, null):Int = 0;
	public var elementCount(default, null):Int = 0;
	public var indexed(default, null):Bool = false;

	private function new() {}

	private function append(index:Int, mesh:Mesh3D, slot:Int):Void {
		indices.push(index);
		slots.push(slot);
		vertexCount += mesh.geometry.vertexCount;
		elementCount += mesh.geometry.elementCount;
		if (mesh.geometry.indexed) indexed = true;
		offsets.push(elementCount);
	}

	/** glTF 蒙皮部件直接位于模型下，只有同一骨架和同一顶点格式才可合并。 */
	public static function build(meshes:Array<Mesh3D>):Array<SkinBatchLayout3D> {
		var result:Array<SkinBatchLayout3D> = [];
		var index:Int = 0;
		while (index < meshes.length) {
			var first:Mesh3D = meshes[index];
			if (first.skinBinding == null || first.material.alpha != 1 || first.material.blendTextureAlpha) {
				index++;
				continue;
			}
			var layout:SkinBatchLayout3D = new SkinBatchLayout3D();
			var materials:Array<Material3D> = [];
			while (index < meshes.length) {
				var mesh:Mesh3D = meshes[index];
				var material:Material3D = mesh.material;
				if (mesh.skinBinding == null || mesh.skinBinding.skin != first.skinBinding.skin
					|| material.alpha != 1 || material.blendTextureAlpha
					|| (mesh.geometry.uvs == null) != (first.geometry.uvs == null)
					|| (mesh.geometry.colors == null) != (first.geometry.colors == null)
					|| (mesh.geometry.uvs1 == null) != (first.geometry.uvs1 == null)) break;
				var slot:Int = materials.indexOf(material);
				if (slot < 0) {
					if (materials.length == SkinBatch3D.MAX_SLOTS) break;
					slot = materials.length;
					materials.push(material);
					layout.sections.push(new SkinBatchLayout3D());
				}
				layout.append(index, mesh, slot);
				layout.sections[slot].append(index, mesh, 0);
				index++;
			}
			if (layout.indices.length > 1) {
				if (layout.sections.length == 1) layout.sections.resize(0);
				result.push(layout);
			}
		}
		return result;
	}
}

/** 每个模型只绑定一次原始部件。保留独立的节点、包围盒、蒙皮和拾取数据。 */
class SkinBatch3D {
	public static inline var MAX_SLOTS:Int = 4;
	public var layout(default, null):SkinBatchLayout3D;
	public var parts(default, null):Array<Mesh3D>;
	public var sections(default, null):Array<SkinBatch3D>;
	public var materials(default, null):Array<Material3D>;

	public function new(plan:SkinBatchLayout3D, meshes:Array<Mesh3D>) {
		layout = plan;
		parts = [for (index in plan.indices) meshes[index]];
		sections = [for (group in plan.sections) new SkinBatch3D(group, meshes)];
		materials = sections.length == 0 ? [parts[0].material] : [for (group in sections) group.parts[0].material];
	}

	/** 求可直接复用同一缓冲的连续区间。被裁剪、变换或更换材质的部件会拆开批次。 */
	public function runLength(queue:Array<Mesh3D>, start:Int, first:Int):Int {
		var parent:Node3D = parts[first].parent;
		var count:Int = 0;
		var end:Int = Std.int(Math.min(parts.length, first + queue.length - start));
		for (i in first...end) {
			var mesh:Mesh3D = parts[i];
			if (queue[start + count] != mesh || mesh.parent != parent || mesh.material != materials[layout.slots[i]]
				|| !mesh._identityOffset) break;
			count++;
		}
		return count;
	}

	/** 多纹理着色器只接收完全不透明的普通采样，其余使用原材质程序。 */
	public function supportsMultiTexture(lit:Bool = false):Bool {
		if (parts[0].geometry.uvs == null) return false;
		var first:Material3D = materials[0];
		for (material in materials) {
			if (material.texture == null || material.alphaCutoff >= 0 || material.texture.minFilter >= 9984) return false;
			if (lit && (material.hasSurfaceMaps() || material.reflectionProbe != null || material.lit != first.lit
				|| !first.matchesBatchStyle(material))) return false;
		}
		return true;
	}
}
