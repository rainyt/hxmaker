package hx.display3d;

import hx.geom.Matrix3D;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;
import hx.material3d.MaterialShader3D;
import hx.material3d.RenderTexture3D;
import hx.render3d.CameraView3D;

/** 水平水面。通过共享片元程序计算波面法线、扩散环和可选的平面反射，不逐帧重建几何。 */
class WaterSurface3D extends Mesh3D {
	private static var _shader:MaterialShader3D;
	/** 同时存在的波纹数量上限：p1 保留最近一次波纹，其余 4 圈放在 uShaderParams[4..7]。 */
	public static inline var MAX_RIPPLES:Int = 5;
	/** 单圈波纹从生成到完全淡出的寿命（秒）。 */
	public static inline var RIPPLE_LIFE:Float = 2.4;
	/** 额外波纹占用的首个 vec4 参数槽，之后依次使用到第 7 槽；须满足 1 + (8 - EXTRA_PARAM_SLOT) == MAX_RIPPLES。 */
	private static inline var EXTRA_PARAM_SLOT:Int = 4;
	private var _time:Float = 0;
	private var _rippleX:Array<Float> = [for (_ in 0...MAX_RIPPLES) 0.0];
	private var _rippleZ:Array<Float> = [for (_ in 0...MAX_RIPPLES) 0.0];
	private var _rippleAge:Array<Float> = [for (_ in 0...MAX_RIPPLES) RIPPLE_LIFE];
	private var _rippleEnergy:Array<Float> = [for (_ in 0...MAX_RIPPLES) 0.0];
	private var _scratch:Matrix3D = new Matrix3D();
	private var _look:Vector3D = new Vector3D();
	private var _scene:Scene3D;
	public var reflection(default, null):CameraView3D;
	public var waveStrength:Float = 0.065;
	public var speed:Float = 1;
	public var reflectionStrength:Float = 0.78;
	public var time(get, never):Float;
	private inline function get_time():Float return _time;

	private static function shader():MaterialShader3D {
		if (_shader != null) return _shader;
		_shader = new MaterialShader3D(null, "
			void addRipple(vec2 q, vec4 ripple, inout vec2 slope, inout float foam) {
				if (ripple.w > 0.0) {
					vec2 delta = q - ripple.xy;
					float len = length(delta);
					float x = len - ripple.z * 1.35;
					float fade = ripple.w * (1.0 - smoothstep(0.05,0.57,abs(x)));
					float ring = cos(x * 22.0);
					slope += delta * (ring * fade * 0.24 / max(len,0.001));
					// 屏幕混合叠加多圈泡沫，单圈时与原公式一致，叠加后不会超过 1。
					foam = 1.0 - (1.0 - foam) * (1.0 - smoothstep(0.52,1.0,ring) * fade);
				}
			}
			vec3 customShade(vec3 color, vec3 pos, vec3 normal, vec3 viewDir, vec2 uv, vec3 albedo,
					vec4 motion, vec4 ripple, vec4 camera, vec4 axis) {
				vec2 q = pos.xz;
				vec2 slope = vec2(0.0);
				if (motion.y > 0.0) {
					float t = motion.x;
					float a = sin(dot(q,vec2(2.3,5.4)) + t*1.4);
					float b = sin(dot(q,vec2(-3.4,7.2)) - t*1.8 + a*0.6);
					float c = cos(dot(q,vec2(6.1,12.0)) + t*2.1 + b);
					slope = motion.y * vec2(0.44*a - 0.34*b + 0.18*c, a + 0.55*b + 0.28*c);
				}
				float foam = 0.0;
				addRipple(q, ripple, slope, foam);
				addRipple(q, uShaderParams[4], slope, foam);
				addRipple(q, uShaderParams[5], slope, foam);
				addRipple(q, uShaderParams[6], slope, foam);
				addRipple(q, uShaderParams[7], slope, foam);
				vec3 n = normalize(vec3(slope.x,1.0,slope.y));
				float facing = clamp(dot(n,viewDir),0.0,1.0);
				float fresnel = pow(1.0-facing,3.0);
				vec3 deep = vColor.rgb * vColor.rgb;
				vec3 water = mix(deep,vec3(0.13,0.48,0.54),fresnel);
				#ifdef TEXTURED
				vec3 d = pos - uEnv[7].xyz;
				d.y = -d.y;
				vec3 up = cross(axis.xyz,camera.xyz);
				float span = camera.w < 0.0 ? -camera.w : max(0.001,dot(d,camera.xyz)*camera.w);
				vec2 st = vec2(dot(d,axis.xyz)/axis.w,dot(d,up)) * (0.5/span) + 0.5;
				// 视口内只收敛波纹偏移，保留反射亮度。视口外才淡出反射。
				vec2 edge = min(st,1.0-st);
				float margin = min(edge.x,edge.y);
				st += slope * vec2(0.052,0.082) * clamp(margin * 20.0,0.0,1.0);
				float valid = smoothstep(-0.02,0.0,margin);
				vec3 reflected = texture2D(uTexture,st).rgb;
				water = mix(water,reflected*reflected,valid * motion.z * (0.42+0.58*fresnel));
				#endif
				vec3 h = normalize(uEnv[1].xyz + viewDir);
				float shine = pow(max(dot(n,h),0.0),150.0);
				return water + uEnv[2].rgb * shine * 0.75 + vec3(0.52,0.91,1.0) * foam;
			}");
		return _shader;
	}

	public function new(width:Float, depth:Float, color:Int = 0x156982) {
		super(Geometry3D.plane(width, depth), color);
		rotationX = -90;
		castShadow = false;
		material.shader = shader();
		material.roughness = 0.18;
	}

	private inline function rippleActive(i:Int):Bool return _rippleEnergy[i] > 0 && _rippleAge[i] < RIPPLE_LIFE;

	/** 新增一圈波纹，世界坐标与场景保持一致；优先使用空闲槽位，池满时替换最旧的一圈。 */
	public function ripple(x:Float, z:Float, strength:Float = 1):Void {
		var energy:Float = Math.max(0, Math.min(1, strength));
		if (!Math.isFinite(x) || !Math.isFinite(z) || !(energy > 0)) return;
		var slot:Int = -1;
		for (i in 0...MAX_RIPPLES) {
			if (!rippleActive(i)) {
				slot = i;
				break;
			}
		}
		if (slot < 0) {
			slot = 0;
			for (i in 1...MAX_RIPPLES) if (_rippleAge[i] > _rippleAge[slot]) slot = i;
		}
		_rippleX[slot] = x;
		_rippleZ[slot] = z;
		_rippleAge[slot] = 0;
		_rippleEnergy[slot] = energy;
	}

	/** 清空全部仍在扩散的波纹。 */
	public function clearRipple():Void {
		for (i in 0...MAX_RIPPLES) {
			_rippleAge[i] = RIPPLE_LIFE;
			_rippleEnergy[i] = 0;
		}
		var p:Array<Float> = material == null ? null : material.shaderParams;
		if (p != null) packRipples(p);
	}

	/** 把波纹池写入参数槽：p1 为最近一次，其余按年龄依次写入 uShaderParams[4..7]，空槽清零。 */
	private function packRipples(p:Array<Float>):Void {
		var newest:Int = -1;
		for (i in 0...MAX_RIPPLES) {
			if (!rippleActive(i)) continue;
			if (newest < 0 || _rippleAge[i] < _rippleAge[newest]) newest = i;
		}
		if (newest < 0) {
			for (j in 4...8) p[j] = 0;
		} else writeRipple(p, 4, newest);
		var used:Int = newest < 0 ? 0 : 1 << newest;
		var extras:Int = MAX_RIPPLES - 1;
		for (s in 0...extras) {
			var pick:Int = -1;
			for (i in 0...MAX_RIPPLES) {
				if ((used & (1 << i)) != 0 || !rippleActive(i)) continue;
				if (pick < 0 || _rippleAge[i] < _rippleAge[pick]) pick = i;
			}
			var base:Int = (EXTRA_PARAM_SLOT + s) * 4;
			if (pick < 0) {
				for (j in 0...4) p[base + j] = 0;
			} else {
				used |= 1 << pick;
				writeRipple(p, base, pick);
			}
		}
	}

	private inline function writeRipple(p:Array<Float>, base:Int, i:Int):Void {
		var age:Float = _rippleAge[i];
		p[base] = _rippleX[i];
		p[base + 1] = _rippleZ[i];
		p[base + 2] = age;
		p[base + 3] = _rippleEnergy[i] * Math.max(0, 1 - age / RIPPLE_LIFE);
	}

	/** 指定不含水面的反射子树，避免递归采样。 */
	public function enableReflection(scene:Scene3D, root:Node3D, width:Int, height:Int, interval:Int = 1):CameraView3D {
		if (scene == null || scene.isDisposed || root == null) throw "反射需要场景和独立的反射子树";
		var parentNode:Node3D = this;
		while (parentNode != null) {
			if (parentNode == root) throw "反射子树不能包含水面";
			parentNode = parentNode.parent;
		}
		if (reflection != null && _scene != scene) disableReflection();
		if (reflection == null) {
			reflection = scene.addView(new CameraView3D(new Camera3D(), new RenderTexture3D(width, height)));
			_scene = scene;
			material.texture = reflection.target;
		} else reflection.target.resize(width, height);
		reflection.root = root;
		reflection.interval = interval;
		reflection.requestRender();
		return reflection;
	}

	public function disableReflection():Void {
		if (reflection == null) return;
		if (_scene != null) _scene.removeView(reflection);
		reflection.target.dispose();
		reflection = null;
		material.texture = null;
		_scene = null;
	}

	/** 在主相机移动之后调用。dt 为零时仍同步反射镜头。 */
	public function update(dt:Float, camera:Camera3D):Void {
		_time += dt * speed;
		if (dt > 0) for (i in 0...MAX_RIPPLES) {
			if (!rippleActive(i)) continue;
			_rippleAge[i] += dt;
			if (_rippleAge[i] >= RIPPLE_LIFE) {
				_rippleAge[i] = RIPPLE_LIFE;
				_rippleEnergy[i] = 0;
			}
		}
		var p:Array<Float> = material.shaderParams;
		p[0] = _time;
		p[1] = Math.max(0, waveStrength);
		p[2] = Math.min(1, Math.max(0, reflectionStrength));
		packRipples(p);
		if (reflection == null) return;
		var mirror:Camera3D = reflection.camera;
		copyWorldTo(_scratch);
		var level:Float = _scratch.rawData[13];
		camera.copyWorldTo(_scratch);
		var m:Array<Float> = _scratch.rawData;
		mirror.setPosition(m[12], 2 * level - m[13], m[14]);
		_look.setTo(mirror.x - m[8], mirror.y + m[9], mirror.z - m[10]);
		mirror.lookAt(_look);
		mirror.fieldOfView = camera.fieldOfView;
		mirror.orthographicHeight = camera.orthographicHeight;
		mirror.near = camera.near;
		mirror.far = camera.far;
		mirror.copyWorldTo(_scratch);
		m = _scratch.rawData;
		p[8] = -m[8];
		p[9] = -m[9];
		p[10] = -m[10];
		p[11] = mirror.orthographicHeight > 0 ? -mirror.orthographicHeight * 0.5 : Math.tan(mirror.fieldOfView * Math.PI / 360);
		p[12] = m[0];
		p[13] = m[1];
		p[14] = m[2];
		p[15] = reflection.target.width / reflection.target.height;
	}
}
