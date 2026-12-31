package hx.display3d;

import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;

/** XZ 高度场，原点为第一个采样点。相邻区块共享边界采样和法线计算。 */
class Terrain3D extends Node3D {
	public var columns(default, null):Int;
	public var rows(default, null):Int;
	public var cellSize(default, null):Float;
	public var chunkSize(default, null):Int;
	public var chunkColumns(default, null):Int;
	public var chunkRows(default, null):Int;
	public var material(default, null):Material3D;
	public var pendingChunks(get, never):Int;
	public var revision(default, null):Int = 0;

	private var _heights:Array<Float>;
	private var _chunks:Array<MeshChunk3D> = [];
	private var _chunkDirty:Array<Bool> = [];
	private var _pending:Array<Int> = [];
	// 仅有碰撞代理时维护区块高度范围。每个节点占两个连续值，根从下标 2 开始。
	private var _heightRanges:Array<Float>;
	private var _rangeUsers:Int = 0;

	@:allow(hx.collision3d.TerrainCollider3D)
	private function retainHeightRanges():Array<Float> {
		if (_rangeUsers++ == 0) {
			var count:Int = _chunks.length;
			_heightRanges = [];
			_heightRanges.resize(count * 4);
			for (id in 0...count) writeRange(id);
			var index:Int = count;
			while (index > 1) mergeRange(--index);
		}
		return _heightRanges;
	}

	@:allow(hx.collision3d.TerrainCollider3D)
	private function releaseHeightRanges():Void {
		if (--_rangeUsers == 0) _heightRanges = null;
	}

	private inline function writeRange(id:Int):Void {
		var bounds:hx.geom.Bounds3D = _chunks[id].geometry.bounds;
		var i:Int = (_chunks.length + id) * 2;
		_heightRanges[i] = bounds.y - bounds.halfY;
		_heightRanges[i + 1] = bounds.y + bounds.halfY;
	}

	private inline function mergeRange(index:Int):Void {
		var i:Int = index * 4;
		_heightRanges[index * 2] = Math.min(_heightRanges[i], _heightRanges[i + 2]);
		_heightRanges[index * 2 + 1] = Math.max(_heightRanges[i + 1], _heightRanges[i + 3]);
	}

	/** columns、rows 是格子数，采样数为 (columns+1) × (rows+1)，按行连续存储。 */
	public function new(columns:Int, rows:Int, cellSize:Float = 1, chunkSize:Int = 32, heights:Array<Float> = null, material:Material3D = null) {
		super();
		if (columns < 1 || rows < 1 || chunkSize < 1 || (columns + 1.) * (rows + 1.) > 0x7fffffff
			|| !(cellSize > 0 && Math.isFinite(cellSize * Math.max(columns, rows)))) throw "地形尺寸无效";
		this.columns = columns;
		this.rows = rows;
		this.cellSize = cellSize;
		this.chunkSize = chunkSize;
		this.material = material == null ? new Material3D() : material;
		chunkColumns = Math.ceil(columns / chunkSize);
		chunkRows = Math.ceil(rows / chunkSize);
		var count:Int = (columns + 1) * (rows + 1);
		if (heights != null) {
			validateSamples(heights, count);
			_heights = heights.copy();
		} else _heights = [for (i in 0...count) 0.0];
		spatialIndexEnabled = true;
		for (row in 0...chunkRows) {
			for (column in 0...chunkColumns) {
				var chunk:MeshChunk3D = new MeshChunk3D(column, row, build(column, row), this.material);
				_chunks.push(chunk);
				_chunkDirty.push(false);
				addChild(chunk);
			}
		}
	}

	private inline function get_pendingChunks():Int return _pending.length;
	public function heights():Array<Float> return _heights.copy();

	public function chunkAt(column:Int, row:Int):MeshChunk3D {
		if (column < 0 || column >= chunkColumns || row < 0 || row >= chunkRows) throw "地形区块越界";
		return _chunks[row * chunkColumns + column];
	}

	private static function validateSamples(values:Array<Float>, count:Int):Void {
		if (values == null || values.length != count) throw "地形采样数量不匹配";
		for (value in values) if (!Math.isFinite(value)) throw "地形高度必须有限";
	}

	private inline function sample(column:Int, row:Int):Float return _heights[row * (columns + 1) + column];

	public function getHeight(column:Int, row:Int):Float {
		if (column < 0 || column > columns || row < 0 || row > rows) throw "地形采样点越界";
		return sample(column, row);
	}

	/** 与实际三角形使用相同的对角线插值。输入、输出均为地形局部坐标。 */
	public function heightAt(x:Float, z:Float):Null<Float> {
		if (!(x >= 0 && z >= 0 && x <= columns * cellSize && z <= rows * cellSize)) return null;
		var u:Float = x / cellSize, v:Float = z / cellSize;
		var column:Int = u >= columns ? columns - 1 : Std.int(u);
		var row:Int = v >= rows ? rows - 1 : Std.int(v);
		u -= column;
		v -= row;
		var b:Float = sample(column + 1, row), c:Float = sample(column, row + 1);
		if (u + v <= 1) return (1 - u - v) * sample(column, row) + u * b + v * c;
		return (u + v - 1) * sample(column + 1, row + 1) + (1 - v) * b + (1 - u) * c;
	}

	public function setHeight(column:Int, row:Int, value:Float):Void {
		if (!Math.isFinite(value)) throw "地形高度必须有限";
		if (getHeight(column, row) == value) return;
		_heights[row * (columns + 1) + column] = value;
		mark(column, row);
	}

	/** 先校验整块，再写入实际改变的样本。调用 flush 汇总多次编辑。 */
	public function setRegion(column:Int, row:Int, width:Int, height:Int, values:Array<Float>):Void {
		if (column < 0 || row < 0 || width < 1 || height < 1 || width > columns + 1 - column || height > rows + 1 - row)
			throw "地形编辑区域越界";
		validateSamples(values, width * height);
		var i:Int = 0;
		for (z in row...(row + height)) {
			var offset:Int = z * (columns + 1);
			for (x in column...(column + width)) {
				var value:Float = values[i++];
				if (_heights[offset + x] == value) continue;
				_heights[offset + x] = value;
				mark(x, z);
			}
		}
	}

	private function mark(x:Int, z:Int):Void {
		// 中心差分会影响上下左右相邻顶点，边界顶点属于两侧区块。
		markVertex(x, z);
		if (x > 0) markVertex(x - 1, z);
		if (x < columns) markVertex(x + 1, z);
		if (z > 0) markVertex(x, z - 1);
		if (z < rows) markVertex(x, z + 1);
	}

	private inline function markVertex(x:Int, z:Int):Void {
		var firstX:Int = x == 0 ? 0 : Std.int((x - 1) / chunkSize);
		var endX:Int = x == columns ? chunkColumns : Std.int(x / chunkSize) + 1;
		var firstZ:Int = z == 0 ? 0 : Std.int((z - 1) / chunkSize);
		var endZ:Int = z == rows ? chunkRows : Std.int(z / chunkSize) + 1;
		for (row in firstZ...endZ) {
			for (column in firstX...endX) {
				var id:Int = row * chunkColumns + column;
				if (!_chunkDirty[id]) {
					_chunkDirty[id] = true;
					_pending.push(id);
				}
			}
		}
	}

	/** 先构建所有待替换几何，避免构建中途失败导致区块接缝错位。返回重建数量。 */
	public function flush():Int {
		var count:Int = _pending.length;
		if (count == 0) return 0;
		var next:Array<Geometry3D> = [];
		for (id in _pending) {
			var chunk:MeshChunk3D = _chunks[id];
			if (chunk.lod != null) throw "地形区块不能绑定独立 LOD";
			next.push(build(chunk.column, chunk.row));
		}
		for (i in 0...count) {
			var id:Int = _pending[i];
			_chunks[id].replaceGeometry(next[i]);
			_chunkDirty[id] = false;
		}
		if (_heightRanges != null) {
			for (id in _pending) {
				writeRange(id);
				var parent:Int = (_chunks.length + id) >> 1;
				while (parent > 0) {
					mergeRange(parent);
					parent >>= 1;
				}
			}
		}
		_pending.resize(0);
		revision++;
		return count;
	}

	/**
	 * 分批构建下一片高度场。返回的任务每次最多构建指定数量的网格，
	 * 全部就绪后一次提交几何、采样与碰撞范围。中途丢弃任务不影响现有地形。
	 */
	public function prepareHeights(values:Array<Float>):Int->Bool {
		validateSamples(values, _heights.length);
		var source:Array<Float> = values.copy();
		var next:Array<Geometry3D> = [];
		var previous:Int = revision;
		var committed:Bool = false;
		return function(budget:Int):Bool {
			if (committed) return true;
			if (budget < 1) throw "地形构建预算必须为正";
			if (revision != previous || _pending.length != 0) throw "分批构建时地形已被修改";
			while (budget-- > 0 && next.length < _chunks.length) {
				var item:MeshChunk3D = _chunks[next.length];
				next.push(build(item.column, item.row, source));
			}
			if (next.length < _chunks.length) return false;
			for (chunk in _chunks) if (chunk.lod != null) throw "地形区块不能绑定独立 LOD";
			_heights = source;
			for (id in 0..._chunks.length) {
				_chunks[id].replaceGeometry(next[id]);
				if (_heightRanges != null) writeRange(id);
			}
			if (_heightRanges != null) {
				var index:Int = _chunks.length;
				while (index > 1) mergeRange(--index);
			}
			revision++;
			committed = true;
			return true;
		};
	}

	private function build(column:Int, row:Int, ?source:Array<Float>):Geometry3D {
		if (source == null) source = _heights;
		var pitch:Int = columns + 1;
		var x0:Int = column * chunkSize, z0:Int = row * chunkSize;
		var x1:Int = x0 + Std.int(Math.min(chunkSize, columns - x0));
		var z1:Int = z0 + Std.int(Math.min(chunkSize, rows - z0));
		var vertices:Array<Float> = [], normals:Array<Float> = [], uvs:Array<Float> = [];
		var indices:Array<Int> = [];
		for (z in z0...(z1 + 1)) {
			var back:Int = z == 0 ? z : z - 1, front:Int = z == rows ? z : z + 1;
			for (x in x0...(x1 + 1)) {
				var left:Int = x == 0 ? x : x - 1, right:Int = x == columns ? x : x + 1;
				var nx:Float = (source[z*pitch+left] - source[z*pitch+right]) / ((right - left) * cellSize);
				var nz:Float = (source[back*pitch+x] - source[front*pitch+x]) / ((front - back) * cellSize);
				var inv:Float = 1 / Math.sqrt(nx * nx + 1 + nz * nz);
				if (!(inv > 0)) throw "地形坡度超出有限范围";
				vertices.push(x * cellSize);
				vertices.push(source[z*pitch+x]);
				vertices.push(z * cellSize);
				vertices.push(1);
				normals.push(nx * inv);
				normals.push(inv);
				normals.push(nz * inv);
				uvs.push(x / columns);
				uvs.push(z / rows);
			}
		}
		var stride:Int = x1 - x0 + 1;
		for (z in 0...(z1 - z0)) {
			for (x in 0...(x1 - x0)) {
				var a:Int = z * stride + x, c:Int = a + stride;
				indices.push(a);
				indices.push(c);
				indices.push(a + 1);
				indices.push(a + 1);
				indices.push(c);
				indices.push(c + 1);
			}
		}
		return new Geometry3D(vertices, uvs, null, normals, indices);
	}
}
