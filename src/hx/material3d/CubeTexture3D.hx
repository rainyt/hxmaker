package hx.material3d;

/** 六个同尺寸 RGBA8 正方形面，按 OpenGL 的 +X、-X、+Y、-Y、+Z、-Z 顺序排列。 */
class CubeTexture3D {
	public var size(default, null):Int;
	public var mipmaps(default, null):Bool;
	public var byteSize(default, null):Float;
	private var _faces:Array<Texture3D>;

	public function new(positiveX:Texture3D, negativeX:Texture3D, positiveY:Texture3D, negativeY:Texture3D,
			positiveZ:Texture3D, negativeZ:Texture3D, mipmaps:Bool = false) {
		_faces = [positiveX, negativeX, positiveY, negativeY, positiveZ, negativeZ];
		if (positiveX == null) throw "天空盒缺少正 X 方向贴图";
		size = positiveX.width;
		for (face in _faces) {
			if (face == null || face.pixels == null || face.width != size || face.height != size)
				throw "天空盒需要六张有像素数据且边长相同的正方形贴图";
		}
		if (mipmaps && (size & (size - 1)) != 0) throw "启用多级纹理时，天空盒边长必须是二的幂";
		this.mipmaps = mipmaps;
		var edge:Int = size;
		byteSize = edge * 24.0 * edge;
		while (mipmaps && edge > 1) {
			edge >>= 1;
			byteSize += edge * 24.0 * edge;
		}
	}

	/** 面共享原始像素，上传后请保持只读。 */
	public inline function getFace(index:Int):Texture3D {
		return _faces[index];
	}
}
