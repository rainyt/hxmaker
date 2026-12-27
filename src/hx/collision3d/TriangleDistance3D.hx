package hx.collision3d;

import hx.geom.Vector3D;

/** 线段到三角形的最近点，供封闭凸坡道的窄相位查询使用。 */
class TriangleDistance3D {
	private static function scaled(value:Vector3D, t:Float):Vector3D {
		return new Vector3D(value.x * t, value.y * t, value.z * t);
	}

	/** 返回给定点到三角形的最近表面点，输入和输出使用相同坐标系。 */
	public static function pointTriangle(p:Vector3D, a:Vector3D, b:Vector3D, c:Vector3D):Vector3D {
		var ab:Vector3D = b.subtract(a),
			ac:Vector3D = c.subtract(a),
			ap:Vector3D = p.subtract(a),
			d1:Float = ab.dotProduct(ap),
			d2:Float = ac.dotProduct(ap);
		if (d1 <= 0 && d2 <= 0)
			return a.clone();
		var bp:Vector3D = p.subtract(b), d3:Float = ab.dotProduct(bp), d4:Float = ac.dotProduct(bp);
		if (d3 >= 0 && d4 <= d3)
			return b.clone();
		var vc:Float = d1 * d4 - d3 * d2;
		if (vc <= 0 && d1 >= 0 && d3 <= 0)
			return a.add(scaled(ab, d1 / (d1 - d3)));
		var cp:Vector3D = p.subtract(c), d5:Float = ab.dotProduct(cp), d6:Float = ac.dotProduct(cp);
		if (d6 >= 0 && d5 <= d6)
			return c.clone();
		var vb:Float = d5 * d2 - d1 * d6;
		if (vb <= 0 && d2 >= 0 && d6 <= 0)
			return a.add(scaled(ac, d2 / (d2 - d6)));
		var va:Float = d3 * d6 - d5 * d4;
		if (va <= 0 && d4 - d3 >= 0 && d5 - d6 >= 0)
			return b.add(scaled(c.subtract(b), (d4 - d3) / ((d4 - d3) + (d5 - d6))));
		var inverse:Float = 1 / (va + vb + vc);
		return a.add(scaled(ab, vb * inverse)).add(scaled(ac, vc * inverse));
	}

	private static function segmentPair(p:Vector3D, q:Vector3D, a:Vector3D, b:Vector3D):TrianglePair3D {
		var d1:Vector3D = q.subtract(p), d2:Vector3D = b.subtract(a), r:Vector3D = p.subtract(a);
		var aa:Float = d1.dotProduct(d1), ee:Float = d2.dotProduct(d2), f:Float = d2.dotProduct(r), s:Float = 0., t:Float = 0.;
		if (aa <= 1e-20)
			t = ee <= 1e-20 ? 0 : CollisionMath3D.clamp(f / ee, 0, 1);
		else {
			var c:Float = d1.dotProduct(r);
			if (ee <= 1e-20)
				s = CollisionMath3D.clamp(-c / aa, 0, 1);
			else {
				var bb:Float = d1.dotProduct(d2), denominator:Float = aa * ee - bb * bb;
				if (denominator > 1e-20)
					s = CollisionMath3D.clamp((bb * f - c * ee) / denominator, 0, 1);
				t = (bb * s + f) / ee;
				if (t < 0) {
					t = 0;
					s = CollisionMath3D.clamp(-c / aa, 0, 1);
				} else if (t > 1) {
					t = 1;
					s = CollisionMath3D.clamp((bb - c) / aa, 0, 1);
				}
			}
		}
		return pair(p.add(scaled(d1, s)), a.add(scaled(d2, t)));
	}

	private static function pair(line:Vector3D, surface:Vector3D):TrianglePair3D {
		var delta:Vector3D = line.subtract(surface);
		return {line: line, surface: surface, distanceSquared: delta.dotProduct(delta)};
	}

	/** 返回线段与三角形之间的最近点对及距离平方。 */
	public static function segmentTriangle(p:Vector3D, q:Vector3D, a:Vector3D, b:Vector3D, c:Vector3D):TrianglePair3D {
		var normal:Vector3D = b.subtract(a).crossProduct(c.subtract(a)),
			delta:Vector3D = q.subtract(p),
			denominator:Float = normal.dotProduct(delta);
		if (Math.abs(denominator) > 1e-14) {
			var t:Float = normal.dotProduct(a.subtract(p)) / denominator;
			if (t >= 0 && t <= 1) {
				var intersection:Vector3D = p.add(scaled(delta, t)),
					closest = pointTriangle(intersection, a, b, c);
				var candidate:TrianglePair3D = pair(intersection, closest);
				if (candidate.distanceSquared < 1e-20)
					return candidate;
			}
		}
		var best:TrianglePair3D = pair(p, pointTriangle(p, a, b, c)),
			end:TrianglePair3D = pair(q, pointTriangle(q, a, b, c));
		if (end.distanceSquared < best.distanceSquared)
			best = end;
		var ab:TrianglePair3D = segmentPair(p, q, a, b);
		var bc:TrianglePair3D = segmentPair(p, q, b, c);
		var ca:TrianglePair3D = segmentPair(p, q, c, a);
		if (ab.distanceSquared < best.distanceSquared) best = ab;
		if (bc.distanceSquared < best.distanceSquared) best = bc;
		if (ca.distanceSquared < best.distanceSquared) best = ca;
		return best;
	}
}

/** 线段与三角形的最近点对，使用输入坐标系。 */
typedef TrianglePair3D = {
	/** 线段上的最近点。 */
	var line:Vector3D;

	/** 三角形表面上的最近点。 */
	var surface:Vector3D;

	/** 最近两点之间的距离平方。 */
	var distanceSquared:Float;
}
