package hx.effect3d;

/** 世界空间加色特效。普通粒子与拖尾段共用固定容量，满时拒绝新粒子。 */
class ParticleSystem3D {
	public var capacity(default, null):Int;
	public var count(default, null):Int = 0;
	public var gravity:Float = 0;
	private var _pool:Array<Particle3D>;

	public function new(capacity:Int = 256) {
		if (capacity <= 0) throw "三维粒子容量必须为正";
		this.capacity = capacity;
		_pool = [for (_ in 0...capacity) new Particle3D()];
	}

	public function emit(x:Float, y:Float, z:Float, vx:Float, vy:Float, vz:Float, color:Int, size:Float, life:Float):Bool {
		if (count >= capacity || !(size > 0 && life > 0)) return false;
		var p:Particle3D = _pool[count++];
		p.x = x; p.y = y; p.z = z;
		p.dx = vx; p.dy = vy; p.dz = vz;
		p.color = color;
		p.size = size;
		p.remaining = life;
		p.inverseLife = 1 / life;
		p.ribbon = false;
		return true;
	}

	@:allow(hx.effect3d.Trail3D)
	private function segment(x:Float, y:Float, z:Float, dx:Float, dy:Float, dz:Float, color:Int, width:Float, life:Float):Void {
		if (emit(x, y, z, dx, dy, dz, color, width, life)) _pool[count - 1].ribbon = true;
	}

	/** 由业务帧更新，使用秒为单位。删除时从活跃区尾部补位。 */
	public function update(dt:Float):Void {
		if (dt <= 0) return;
		var i:Int = count;
		while (i > 0) {
			var p:Particle3D = _pool[--i];
			p.remaining -= dt;
			if (p.remaining <= 0) {
				_pool[i] = _pool[--count];
				_pool[count] = p;
			} else if (!p.ribbon) {
				p.x += p.dx * dt;
				p.y += (p.dy + 0.5 * gravity * dt) * dt;
				p.z += p.dz * dt;
				p.dy += gravity * dt;
			}
		}
	}

	public inline function clear():Void {
		count = 0;
	}

	@:noCompletion public inline function getParticle(index:Int):Particle3D {
		return _pool[index];
	}
}

/** 粒子存速度，拖尾段存起点至终点的位移。 */
class Particle3D {
	public var x:Float;
	public var y:Float;
	public var z:Float;
	public var dx:Float;
	public var dy:Float;
	public var dz:Float;
	public var size:Float;
	public var color:Int;
	public var remaining:Float;
	public var inverseLife:Float;
	public var ribbon:Bool;
	public function new() {}
}
