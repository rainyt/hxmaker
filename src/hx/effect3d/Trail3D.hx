package hx.effect3d;

/** 以世界坐标采样轨迹，瞬移或暂停后调用 reset 断开轨迹。 */
class Trail3D {
	public var color:Int;
	public var width:Float;
	public var life:Float;
	public var minDistance:Float = 0.012;
	private var _system:ParticleSystem3D;
	private var _ready:Bool = false;
	private var _x:Float;
	private var _y:Float;
	private var _z:Float;

	public function new(system:ParticleSystem3D, color:Int, width:Float = 0.08, life:Float = 0.25) {
		_system = system;
		this.color = color;
		this.width = width;
		this.life = life;
	}

	public function sample(x:Float, y:Float, z:Float):Void {
		if (_ready) {
			var dx:Float = x - _x, dy:Float = y - _y, dz:Float = z - _z;
			if (dx * dx + dy * dy + dz * dz < minDistance * minDistance) return;
			_system.segment(_x, _y, _z, dx, dy, dz, color, width, life);
		}
		_x = x; _y = y; _z = z;
		_ready = true;
	}

	public inline function reset():Void {
		_ready = false;
	}
}
