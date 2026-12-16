package hx.timeline;

import motion.easing.*;

/** 仅复用数学函数，显式引用避免发布构建裁剪。 */
class TimelineEasing {
	public static function resolve(name:String):IEasing {
		return switch name {
			case null, "Linear.easeNone": null;
			case "Quad.easeIn": Quad.easeIn;
			case "Quad.easeOut": Quad.easeOut;
			case "Quad.easeInOut": Quad.easeInOut;
			case "Cubic.easeIn": Cubic.easeIn;
			case "Cubic.easeOut": Cubic.easeOut;
			case "Cubic.easeInOut": Cubic.easeInOut;
			case "Quart.easeIn": Quart.easeIn;
			case "Quart.easeOut": Quart.easeOut;
			case "Quart.easeInOut": Quart.easeInOut;
			case "Quint.easeIn": Quint.easeIn;
			case "Quint.easeOut": Quint.easeOut;
			case "Quint.easeInOut": Quint.easeInOut;
			case "Expo.easeIn": Expo.easeIn;
			case "Expo.easeOut": Expo.easeOut;
			case "Expo.easeInOut": Expo.easeInOut;
			case "Back.easeIn": Back.easeIn;
			case "Back.easeOut": Back.easeOut;
			case "Back.easeInOut": Back.easeInOut;
			case "Bounce.easeIn": Bounce.easeIn;
			case "Bounce.easeOut": Bounce.easeOut;
			case "Bounce.easeInOut": Bounce.easeInOut;
			case "Elastic.easeIn": Elastic.easeIn;
			case "Elastic.easeOut": Elastic.easeOut;
			case "Elastic.easeInOut": Elastic.easeInOut;
			case "Sine.easeIn": Sine.easeIn;
			case "Sine.easeOut": Sine.easeOut;
			case "Sine.easeInOut": Sine.easeInOut;
			default: throw '未知缓动函数 $name';
		};
	}
}
