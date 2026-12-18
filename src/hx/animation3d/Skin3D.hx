package hx.animation3d;

import hx.formats.gltf.GltfData.GltfSkinData;
import hx.geom.Matrix3D;

/** 一个实例中的同一蒙皮只更新一次关节矩阵，结果在模型空间中。 */
class Skin3D {
	public var matrices(default, null):Array<Matrix3D>;
	public var version(default, null):Int = 0;
	public var gpuEnabled:Bool = true;
	private var _source:GltfSkinData;

	public function new(source:GltfSkinData) {
		_source = source;
		matrices = [for (i in source.joints) new Matrix3D()];
	}

	public function update(globals:Array<Matrix3D>):Void {
		for (i in 0...matrices.length) {
			matrices[i].copyRawDataFrom(_source.inverseBindMatrices[i]);
			matrices[i].append(globals[_source.joints[i]]);
		}
		version++;
	}
}
