package hx.render3d;

/** 蒙皮网格合批策略，透明队列始终保持独立排序。 */
enum abstract BatchMode3D(Int) {
	var OFF = 0;
	var MATERIAL = 1;
	var MULTI_TEXTURE = 2;
}
