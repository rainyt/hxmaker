package hx.animation3d;

/** 按状态管理片段和过渡。由调用方更新条件后，每帧驱动一次。 */
class AnimationStateMachine3D {
	public var player(default, null):AnimationPlayer3D;
	public var currentState(default, null):String;

	private var _states:Map<String, AnimationState3D> = [];
	private var _updating:Bool = false;

	public function new(player:AnimationPlayer3D) {
		if (player == null) throw "动画状态机需要播放器";
		this.player = player;
	}

	/** fade 是进入此状态时的默认过渡秒数，首次进入直接播放。 */
	public function addState(name:String, clip:String, loop:Bool = true, fade:Float = 0):Void {
		if (name == null || name == "" || _states.exists(name) || !player.names.contains(clip))
			throw "动画状态名称重复、无效或找不到对应片段";
		if (!(fade >= 0 && Math.isFinite(fade))) throw "状态过渡时间必须是非负有限秒数";
		_states.set(name, {clip: clip, loop: loop, fade: fade, transitions: []});
	}

	/** 同一来源按注册顺序检查，首个满足条件的过渡生效。 */
	public function addTransition(from:String, to:String, condition:Void->Bool):Void {
		var source:AnimationState3D = getState(from);
		getState(to);
		if (from == to || condition == null) throw "动画过渡需要不同的目标状态和有效条件";
		source.transitions.push({to: to, condition: condition});
	}

	/** 切换到目标状态；显式要求重播时从当前片段起点重新播放。 */
	public function setState(name:String, restart:Bool = false):Void {
		var state:AnimationState3D = getState(name);
		if (currentState == name && !restart) return;
		var previous:String = currentState;
		currentState = name;
		try {
			if (previous == null || state.fade == 0 || player.currentName == state.clip)
				player.play(state.clip, state.loop);
			else
				player.crossFade(state.clip, state.fade, state.loop);
		} catch (error:Dynamic) {
			if (currentState == name && player.currentName != state.clip) currentState = previous;
			throw error;
		}
	}

	/** 检查当前状态的过渡，然后推进播放器。每次最多自动切换一次。 */
	public function update(dt:Float):Void {
		if (!(dt >= 0 && Math.isFinite(dt))) throw "动画状态机时间步长必须是非负有限秒数";
		if (currentState == null || _updating) return;
		_updating = true;
		try {
			var origin:String = currentState;
			var state:AnimationState3D = getState(origin);
			for (transition in state.transitions) {
				var matches:Bool = transition.condition();
				if (currentState != origin) break;
				if (matches) {
					setState(transition.to);
					break;
				}
			}
			player.update(dt);
		} catch (error:Dynamic) {
			_updating = false;
			throw error;
		}
		_updating = false;
	}

	private function getState(name:String):AnimationState3D {
		var state:AnimationState3D = _states.get(name);
		if (state == null) throw "找不到动画状态：" + name;
		return state;
	}
}

private typedef AnimationState3D = {
	var clip:String;
	var loop:Bool;
	var fade:Float;
	var transitions:Array<AnimationTransition3D>;
}

private typedef AnimationTransition3D = {
	var to:String;
	var condition:Void->Bool;
}
