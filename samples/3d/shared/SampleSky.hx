package;

import haxe.io.Bytes;
import hx.geom.Vector3D;
import hx.light.CloudQuality3D;
import hx.light.Environment3D;
import hx.light.Sky3D;
import hx.light.VolumeClouds3D;
import hx.material3d.CubeTexture3D;
import hx.material3d.Texture3D;

/** 示例专用的六面测试图。按同一条世界方向着色，跨面观察时可以检查朝向和接缝。 */
class SampleSky {
	private static inline var SIZE:Int = 256;
	public static inline var PROCEDURAL_ZENITH:Int = 0x1d4f95;
	public static inline var PROCEDURAL_HORIZON:Int = 0xa9c9ea;
	public static inline var PROCEDURAL_GROUND:Int = 0x263041;
	public static inline var NIGHT_ZENITH:Int = 0x081026;
	public static inline var NIGHT_HORIZON:Int = 0x17264a;
	public static inline var NIGHT_GROUND:Int = 0x070b14;
	public static inline var SUNSET_ZENITH:Int = 0x27345e;
	public static inline var SUNSET_HORIZON:Int = 0xe38d4f;
	public static inline var SUNSET_GROUND:Int = 0x1c1a24;
	public static inline var DAY_ZENITH:Int = 0x2a6cc2;
	public static inline var DAY_HORIZON:Int = 0xbdd9f5;
	public static inline var DAY_GROUND:Int = 0x32465c;
	public static inline var NO_SUN_HEIGHT:Int = -999;
	public static var labels:Array<String> = ["关闭天空","渐变天空","六面天空","程序化天空","双天空混合","夜空","日落","白天"];
	public static var keys:Array<String> = ["off","gradient","cube","procedural","blend","night","sunset","day"];

	/** 程序化类模式：procedural 与三个 P2 预设共用同一套程序化天空路径。 */
	public static inline function isProcedural(mode:String):Bool {
		return mode == "procedural" || mode == "night" || mode == "sunset" || mode == "day";
	}

	public static inline function isExtendedMode(mode:String):Bool {
		return isProcedural(mode) || mode == "blend";
	}

	/** 可随 skyRotationY 旋转的示例天空：六面盒、程序化、混合与 P2 预设。 */
	public static inline function isRotatable(mode:String):Bool {
		return isExtendedMode(mode) || mode == "cube";
	}

	public static inline function modeStars(mode:String):Bool {
		return mode == "night";
	}

	public static inline function modeAtmosphere(mode:String):Bool {
		return mode == "night" || mode == "sunset" || mode == "day";
	}

	public static function modeSunPreset(mode:String):String {
		return switch (mode) {
			case "night": "off";
			case "sunset": "dusk";
			case "day": "noon";
			case "procedural", "blend": "dusk";
			default: "off";
		};
	}

	public static function modeMoonPreset(mode:String):String {
		return mode == "night" || mode == "procedural" || mode == "blend" ? "night" : "off";
	}

	public static function modeSunHeight(mode:String):Int {
		return switch (mode) {
			case "night": -20;
			case "sunset": 10;
			case "day": 25;
			default: NO_SUN_HEIGHT;
		};
	}

	public static function create():CubeTexture3D {
		return new CubeTexture3D(face(0), face(1), face(2), face(3), face(4), face(5), true);
	}

	/** 第二套示例天空：暖色极光带与不同星座，和第一套在方向与色调上明显不同，供双天空混合观察。 */
	public static function createSecond():CubeTexture3D {
		return new CubeTexture3D(secondFace(0), secondFace(1), secondFace(2), secondFace(3), secondFace(4), secondFace(5), true);
	}

	/** 示例共用的天空配置：保留原有渐变/六面路径，仅在启用扩展时创建 Sky3D。 */
	public static function applySky(env:Environment3D, skyMode:String, mixPercent:Int, clouds:String, sunPreset:String, moonPreset:String,
			yaw:Float, primary:CubeTexture3D, secondary:CubeTexture3D,
			stars:Bool = false, atmosphere:Bool = false, starDensity:Int = 55, sunHeight:Int = NO_SUN_HEIGHT,
			volume:String = "off", cloudShadow:Bool = false, volumeCoverage:Int = 55, alignSun:Bool = false):Void {
		var previous:Sky3D = env.sky;
		var offsetX:Float = previous != null ? previous.cloudOffsetX : 0;
		var offsetY:Float = previous != null ? previous.cloudOffsetY : 0;
		var oldVolumeX:Float = previous != null && previous.volume != null ? previous.volume.offsetX : 0;
		var oldVolumeY:Float = previous != null && previous.volume != null ? previous.volume.offsetY : 0;
		var oldPhase:Float = previous != null ? previous.starPhase : 0;
		env.skyRotationY = yaw;
		env.skyCube = null;
		env.skyTexture = null;
		env.sky = null;
		env.skyEnabled = skyMode != "off";
		if (skyMode == "off") return;
		var useProcedural:Bool = isProcedural(skyMode);
		var useCube:Bool = skyMode == "cube" || skyMode == "blend";
		var mix:Float = mixPercent < 0 ? 0 : mixPercent > 100 ? 1 : mixPercent / 100;
		var blend:Bool = skyMode == "blend" && mix > 0;
		var cq:CloudQuality3D = clouds == "low" ? LOW : clouds == "high" ? HIGH : OFF;
		var useVolume:Bool = useProcedural && volume != "off";
		if (useCube && primary != null) env.skyCube = primary;
		var needExtended:Bool = useProcedural || blend || cq != OFF || sunPreset != "off" || moonPreset != "off" || stars || atmosphere || useVolume;
		if (!needExtended) return;
		var sky:Sky3D = new Sky3D();
		sky.procedural = useProcedural;
		sky.clouds = cq;
		sky.cloudScale = 1.45;
		sky.cloudCoverage = 0.48;
		sky.cloudSoftness = 0.28;
		sky.cloudOffsetX = offsetX;
		sky.cloudOffsetY = offsetY;
		if (useVolume) {
			var vol:VolumeClouds3D = new VolumeClouds3D();
			vol.quality = volume == "low" ? LOW : HIGH;
			vol.baseHeight = 16;
			vol.thickness = 12;
			vol.worldScale = 160;
			vol.coverage = Math.max(0, Math.min(100, volumeCoverage)) / 100;
			vol.density = 0.85;
			vol.offsetX = wrapUnit(oldVolumeX);
			vol.offsetY = wrapUnit(oldVolumeY);
			vol.cloudShadow = cloudShadow;
			vol.cloudShadowStrength = 0.72;
			sky.volume = vol;
		}
		sky.stars = stars;
		sky.starIntensity = 1.0;
		sky.starDensity = Math.max(0, Math.min(100, starDensity)) / 100;
		sky.starPhase = oldPhase;
		sky.starTwinkle = stars ? 0.25 : 0.0;
		sky.atmosphere = atmosphere;
		sky.atmosphereIntensity = 1.0;
		sky.atmosphereHaze = skyMode == "sunset" ? 0.42 : skyMode == "night" ? 0.30 : 0.34;
		sky.atmosphereForward = skyMode == "sunset" ? 0.88 : 0.68;
		if (blend) {
			if (secondary != null) sky.secondCube = secondary;
			sky.blend = mix;
		}
		var showSun:Bool = sunPreset == "follow" || sunPreset == "noon" || sunPreset == "dusk";
		var baseX:Float = 0, baseY:Float = 0, baseZ:Float = 0;
		var hasBase:Bool = false;
		var followMain:Bool = false;
		if (sunPreset == "follow") {
			followMain = true;
			if (env.sun != null && env.sun.direction != null) {
				var d:Vector3D = env.sun.direction;
				baseX = -d.x;
				baseY = -d.y;
				baseZ = -d.z;
				hasBase = true;
			}
		} else if (sunPreset == "noon") {
			baseX = 0.05;
			baseY = 0.20;
			baseZ = -1.0;
			hasBase = true;
		} else if (sunPreset == "dusk") {
			baseX = 0.42;
			baseY = 0.19;
			baseZ = -1.0;
			hasBase = true;
		} else if (skyMode == "night") {
			baseX = -0.25;
			baseY = -0.35;
			baseZ = -1.0;
			hasBase = true;
		} else if (skyMode == "sunset") {
			baseX = 0.42;
			baseY = 0.19;
			baseZ = -1.0;
			hasBase = true;
		} else if (skyMode == "day") {
			baseX = 0.05;
			baseY = 0.50;
			baseZ = -1.0;
			hasBase = true;
		} else if (useProcedural && sunPreset == "off") {
			followMain = true;
			if (env.sun != null && env.sun.direction != null) {
				var d:Vector3D = env.sun.direction;
				baseX = -d.x;
				baseY = -d.y;
				baseZ = -d.z;
				hasBase = true;
			}
		}
		var adjustHeight:Bool = useProcedural && sunHeight != NO_SUN_HEIGHT && hasBase;
		if (showSun) {
			switch (sunPreset) {
				case "follow":
					sky.sunColor = 0xfff1d0;
					sky.sunRadius = 2.2;
					sky.sunGlow = 1.0;
				case "noon":
					sky.sunColor = 0xfff6e2;
					sky.sunRadius = 2.0;
					sky.sunGlow = 0.9;
				default:
					sky.sunColor = 0xffa85a;
					sky.sunRadius = 2.6;
					sky.sunGlow = 1.25;
			}
		}
		if (adjustHeight) {
			var elevation:Float = Math.max(-90, Math.min(90, sunHeight)) * Math.PI / 180;
			var horizontal:Float = Math.sqrt(baseX * baseX + baseZ * baseZ);
			var hx:Float = horizontal > 0.0001 ? baseX / horizontal : 0.0;
			var hz:Float = horizontal > 0.0001 ? baseZ / horizontal : -1.0;
			var ce:Float = Math.cos(elevation);
			sky.sunFollowMainLight = false;
			sky.sunDirection.setTo(hx * ce, Math.sin(elevation), hz * ce);
			sky.sunVisible = showSun;
		} else if (showSun) {
			switch (sunPreset) {
				case "follow":
					sky.sunVisible = true;
					sky.sunFollowMainLight = true;
					sky.sunColor = 0xfff1d0;
					sky.sunRadius = 2.2;
					sky.sunGlow = 1.0;
				case "noon":
					sky.sunVisible = true;
					sky.sunFollowMainLight = false;
					sky.sunDirection.setTo(0.05, 0.20, -1.0);
					sky.sunColor = 0xfff6e2;
					sky.sunRadius = 2.0;
					sky.sunGlow = 0.9;
				default:
					sky.sunVisible = true;
					sky.sunFollowMainLight = false;
					sky.sunDirection.setTo(0.42, 0.19, -1.0);
					sky.sunColor = 0xffa85a;
					sky.sunRadius = 2.6;
					sky.sunGlow = 1.25;
			}
		} else if (skyMode == "night" || skyMode == "sunset" || skyMode == "day") {
			if (hasBase) {
				var inv:Float = 1 / Math.sqrt(baseX * baseX + baseY * baseY + baseZ * baseZ);
				sky.sunFollowMainLight = false;
				sky.sunDirection.setTo(baseX * inv, baseY * inv, baseZ * inv);
			}
			sky.sunVisible = false;
		}
		if (adjustHeight && !showSun) sky.sunVisible = false;
		switch (moonPreset) {
			case "night":
				sky.moonVisible = true;
				sky.moonFollowMainLight = false;
				sky.moonDirection.setTo(-0.45, 0.18, -1.0);
				sky.moonColor = 0xdde9ff;
				sky.moonRadius = 1.7;
				sky.moonGlow = 0.42;
			case "follow":
				sky.moonVisible = true;
				sky.moonFollowMainLight = true;
				sky.moonColor = 0xdde9ff;
				sky.moonRadius = 1.6;
				sky.moonGlow = 0.35;
			default:
		}
		if (useProcedural) {
			if (skyMode == "night") {
				env.skyColor = NIGHT_ZENITH;
				env.horizonColor = NIGHT_HORIZON;
				sky.groundColor = NIGHT_GROUND;
			} else if (skyMode == "sunset") {
				env.skyColor = SUNSET_ZENITH;
				env.horizonColor = SUNSET_HORIZON;
				sky.groundColor = SUNSET_GROUND;
			} else if (skyMode == "day") {
				env.skyColor = DAY_ZENITH;
				env.horizonColor = DAY_HORIZON;
				sky.groundColor = DAY_GROUND;
			} else {
				env.skyColor = PROCEDURAL_ZENITH;
				env.horizonColor = PROCEDURAL_HORIZON;
				sky.groundColor = PROCEDURAL_GROUND;
			}
		}
		if (useVolume || alignSun) {
			// 对照组共用较弱的太阳光晕，避免高光盖住云缘。只调整示例，不改变引擎的天空参数。
			sky.sunGlow *= 0.32;
			sky.atmosphereForward *= 0.06;
		}
		if ((useVolume || alignSun) && !sky.sunFollowMainLight && sky.sunDirection != null) {
			// P3 预设/volume 对照场景让主方向光与天空太阳方向一致，云影投影与可见日轮保持同向。
			var d:Vector3D = sky.sunDirection;
			var len:Float = Math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z);
			if (len > 0.0001 && Math.isFinite(len)) env.sun.direction.setTo(-d.x / len, -d.y / len, -d.z / len);
		}
		env.sky = sky;
	}

	/** 由示例按帧推进云偏移与有界星空相位；引擎不内置时间或天气逻辑。 */
	public static function animateSky(env:Environment3D, dt:Float):Void {
		if (env == null || env.sky == null) return;
		var sky:Sky3D = env.sky;
		if (sky.clouds != OFF) {
			sky.cloudOffsetX += dt * 0.018;
			sky.cloudOffsetY += dt * 0.006;
		}
		if (sky.stars) {
			sky.starPhase += dt * 0.11;
			sky.starPhase -= Math.floor(sky.starPhase);
		}
		if (sky.volume != null) {
			var nextX:Float = sky.volume.offsetX + dt * 0.025;
			var nextY:Float = sky.volume.offsetY + dt * 0.009;
			if (Math.isFinite(nextX)) sky.volume.offsetX = wrapUnit(nextX);
			if (Math.isFinite(nextY)) sky.volume.offsetY = wrapUnit(nextY);
		}
	}

	/** 风偏移按噪声纹理周期 1 包裹，长期运行保持有界。 */
	public static inline function wrapUnit(value:Float):Float {
		if (!Math.isFinite(value)) return 0;
		var wrapped:Float = value - Math.floor(value);
		return wrapped < 0 ? wrapped + 1 : wrapped;
	}

	private static function secondFace(index:Int):Texture3D {
		var bytes:Bytes = Bytes.alloc(SIZE * SIZE * 4);
		var offset:Int = 0;
		for (row in 0...SIZE) {
			var v:Float = (row + 0.5) * 2 / SIZE - 1;
			for (col in 0...SIZE) {
				var u:Float = (col + 0.5) * 2 / SIZE - 1;
				var x:Float = 0, y:Float = 0, z:Float = 0;
				switch (index) {
					case 0: x = 1; y = -v; z = -u;
					case 1: x = -1; y = -v; z = u;
					case 2: x = u; y = 1; z = v;
					case 3: x = u; y = -1; z = -v;
					case 4: x = u; y = -v; z = 1;
					case 5: x = -u; y = -v; z = -1;
				}
				var inv:Float = 1 / Math.sqrt(1 + u * u + v * v);
				x *= inv; y *= inv; z *= inv;
				var up:Float = Math.max(0, y);
				// 暖色地平线过渡到紫色天顶，再用一条宽而柔和的极光带形成冷暖层次，不覆盖整个上半球。
				var horizon:Float = Math.exp(-up * 4.2);
				var r:Float = 32 + 196 * horizon;
				var g:Float = 26 + 104 * horizon + 42 * (1 - up) * up;
				var b:Float = 78 + 24 * (1 - up) * horizon + 64 * up;
				var wave:Float = 0.5 + 0.5 * Math.sin(x * 2.1 + z * 1.7);
				var bandPos:Float = 0.30 + 0.10 * wave;
				var bandDelta:Float = (y - bandPos) * 3.6;
				var band:Float = Math.exp(-bandDelta * bandDelta);
				var skyMask:Float = Math.max(0, Math.min(1, (y + 0.02) * 18));
				r += band * skyMask * 48;
				g += band * skyMask * 82;
				b += band * skyMask * 104;
				// 地平线以下的远山剪影，不再覆盖上半球。
				var hill:Float = -0.075 - 0.045 * Math.sin(x * 2.6 + z * 1.8) - 0.022 * Math.sin(x * 5.7 - z * 4.9);
				var land:Float = Math.max(0, Math.min(1, (hill - y) * 16));
				r = r * (1 - land) + 20 * land;
				g = g * (1 - land) + 18 * land;
				b = b * (1 - land) + 36 * land;
				// 面内网格散点星光，避免线性正弦形成整条等值线。
				var gx:Int = Std.int((u + 1) * 38);
				var gy:Int = Std.int((v + 1) * 38);
				var lx:Float = (u + 1) * 38 - gx;
				var ly:Float = (v + 1) * 38 - gy;
				var hash:Int = (gx * 73856093) ^ (gy * 19349663) ^ (index * 83492791);
				if ((hash & 2047) < 20) {
					var cx:Float = 0.22 + ((hash >> 11) & 255) / 255.0 * 0.56;
					var cy:Float = 0.22 + ((hash >> 19) & 255) / 255.0 * 0.56;
					var dx:Float = lx - cx, dy:Float = ly - cy;
					var glow:Float = Math.max(0, 1 - (dx * dx + dy * dy) / 0.035);
					var star:Float = glow * glow * Math.max(0, Math.min(1, (y - 0.04) * 8));
					r += star * 190;
					g += star * 175;
					b += star * 160;
				}
				bytes.set(offset++, Std.int(Math.max(0, Math.min(255, r))));
				bytes.set(offset++, Std.int(Math.max(0, Math.min(255, g))));
				bytes.set(offset++, Std.int(Math.max(0, Math.min(255, b))));
				bytes.set(offset++, 255);
			}
		}
		return new Texture3D(SIZE, SIZE, bytes);
	}

	private static function face(index:Int):Texture3D {
		var bytes:Bytes = Bytes.alloc(SIZE * SIZE * 4);
		var offset:Int = 0;
		for (row in 0...SIZE) {
			var v:Float = (row + 0.5) * 2 / SIZE - 1;
			for (col in 0...SIZE) {
				var u:Float = (col + 0.5) * 2 / SIZE - 1;
				var x:Float = 0, y:Float = 0, z:Float = 0;
				switch (index) {
					case 0: x = 1; y = -v; z = -u;
					case 1: x = -1; y = -v; z = u;
					case 2: x = u; y = 1; z = v;
					case 3: x = u; y = -1; z = -v;
					case 4: x = u; y = -v; z = 1;
					case 5: x = -u; y = -v; z = -1;
				}
				var inv:Float = 1 / Math.sqrt(1 + u*u + v*v);
				x *= inv; y *= inv; z *= inv;
				var a:Float = Math.atan2(x, -z);
				var glow:Float = Math.exp(-Math.max(y, 0) * 9);
				var disc:Float = Math.max(0, 1 - (x * 0.34 + y * 0.062 - z * 0.93837945));
				var sun:Float = Math.exp(-disc * 120) + 1.9 * Math.min(1, Math.max(0, (0.00055 - disc) / 0.00032));
				var r:Float = 10 + glow * 222 + 110 * sun;
				var g:Float = 24 + glow * 111 + 90 * sun;
				var b:Float = 56 + glow * 78 + 54 * sun;
				// 在边界两侧混合约一个纹素，降低低分辨率天空旋转时的闪烁。
				var distant:Float = 0.032 + 0.035 * Math.cos(13*a) + 0.015 * Math.sin(29*a) + 0.007 * Math.cos(51*a);
				var near:Float = -0.012 + 0.042 * Math.sin(9*a) + 0.011 * Math.sin(21*a);
				var blend:Float = Math.max(0, Math.min(1, 0.5 + (distant - y) * 76));
				r += (69 - r) * blend;
				g += (68 - g) * blend;
				b += (107 - b) * blend;
				blend = Math.max(0, Math.min(1, 0.5 + (near - y) * 76));
				r += (26 - r) * blend;
				g += (42 - g) * blend;
				b += (79 - b) * blend;
				bytes.set(offset++, Std.int(Math.min(255, r)));
				bytes.set(offset++, Std.int(Math.min(255, g)));
				bytes.set(offset++, Std.int(Math.min(255, b)));
				bytes.set(offset++, 255);
			}
		}
		return new Texture3D(SIZE, SIZE, bytes);
	}
}
