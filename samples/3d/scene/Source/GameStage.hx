package;

import hx.assets.AssetObject;
import hx.assets.Assets;
import hx.assets.ModelAsset;
import hx.core.Hxmaker;
import hx.display.Stage;
import hx.display3d.*;
import hx.events.Event;
import hx.events.FutureErrorEvent;
import hx.geom.Bounds3D;
import hx.geom.Matrix3D;
import hx.geom.Vector3D;
import hx.render3d.PickResult3D;
import hx.scene3d.Prefab3D;
import hx.scene3d.SceneAsset3D;
import hx.scene3d.SceneInstance3D;
import hx.scene3d.SceneInteraction3D;
import js.Browser;
import js.html.Blob;
import js.html.DOMElement;
import js.html.FileReader;
import js.html.InputElement;
import js.html.MouseEvent;
import js.html.URL;

/** 直接通过场景资产完成编辑、序列化和重新挂接。 */
class GameStage extends Stage {
	private var _live:SceneInstance3D;
	private var _camera:Camera3D;
	private var _terrain:Terrain3D;
	private var _grove:Node3D;
	private var _prefab:Prefab3D;
	private var _brush:Prefab3D;
	private var _placements:Array<SceneInstance3D> = [];
	private var _templateIndex:Int = -1;
	private var _surface:DOMElement;
	private var _file:InputElement;
	private var _reader:FileReader;
	private var _tool:String = "raise";
	private var _tools:Array<String> = ["raise", "lower", "place", "removePrefab", "navigate", "barrier", "moveBarrier"];
	private var _assets:Assets;
	private var _model:ModelAsset;
	private var _walker:HighlandWalker;
	private var _walkButton:js.html.ButtonElement;
	private var _waiting:Bool = false;
	private var _released:Bool = false;
	private var _items:Array<SceneInteraction3D> = [];
	private var _configList:js.html.SelectElement;
	private var _configEnabled:InputElement;

	override public function onStageInit():Void {
		super.onStageInit();
		_surface = element("surface");
		_file = cast element("file");
		_configList = cast element("configList");
		_configEnabled = cast element("configEnabled");
		_configList.onchange = function(_:js.html.Event):Void showConfig();
		_configEnabled.onchange = function(_:js.html.Event):Void toggleConfig();
		_surface.addEventListener("click", edit);
		Browser.window.addEventListener("resize", resizeSurface);
		addEventListener(Event.REMOVED_FROM_STAGE, release);
		for (id in _tools) bindTool(id);
		_walkButton = cast element("walk");
		_walkButton.onclick = function(_:MouseEvent):Void {
			_walkButton.blur();
			if (_walker != null) stopWalk();
			else startWalk();
		};
		element("gate").onclick = function(_:MouseEvent):Void {
			if (_walker != null) status(_walker.toggleGate());
		};
		element("goMarker").onclick = function(_:MouseEvent):Void {
			if (_walker != null) status(_walker.goMarker());
		};
		element("clearBarriers").onclick = function(_:MouseEvent):Void {
			if (_walker == null) return;
			_walker.clearBarriers();
			status("路障已清空。");
		};
		element("stopRoute").onclick = function(_:MouseEvent):Void {
			if (_walker == null) return;
			_walker.stopRoute();
			status("已取消导航目标。");
		};
		element("reset").onclick = function(_:MouseEvent):Void reset();
		element("reload").onclick = function(_:MouseEvent):Void {
			try {
				var json:String = capture().toJson();
				open(SceneAsset3D.parse(json), true);
			} catch (error:Dynamic) status(Std.string(error));
		};
		element("save").onclick = function(_:MouseEvent):Void {
			try download("scene.json", capture().toJson()) catch (error:Dynamic) status(Std.string(error));
		};
		element("template").onclick = function(_:MouseEvent):Void {
			try download("prefab.json", _prefab.toJson()) catch (error:Dynamic) status(Std.string(error));
		};
		_file.onchange = function(_:js.html.Event):Void loadFile();
		resizeSurface(null);
		reset();
	}

	private inline function element(id:String):DOMElement return Browser.document.getElementById(id);
	private function status(text:String):Void element("status").textContent = text;

	/** 临时摘下整个预览子树，场景文件不保存试走角色、寻路标记和临时路障。 */
	private function capture():SceneAsset3D {
		if (_walker == null) return _live.capture();
		_live.root.removeChild(_walker.preview);
		var asset:SceneAsset3D;
		try {
			asset = _live.capture();
		} catch (error:Dynamic) {
			_live.root.addChild(_walker.preview);
			throw error;
		}
		_live.root.addChild(_walker.preview);
		return asset;
	}

	private function startWalk():Void {
		if (_terrain == null || _walker != null) return;
		if (_model == null) {
			_waiting = true;
			_walkButton.disabled = true;
			status("正在载入试走角色…");
			if (_assets != null) return;
			_assets = new Assets();
			_assets.loadModel("assets/robot.glb");
			_assets.onComplete(function(result:AssetObject<Assets>):Void {
				if (_released) {
					result.data.clean();
					return;
				}
				_model = result.data.getModel("robot");
				if (_model == null) {
					_assets.clean();
					_assets = null;
					if (_waiting) {
						_waiting = false;
						_walkButton.disabled = false;
						status("未找到机器人模型。");
					}
					return;
				}
				if (_waiting) startWalk();
			});
			_assets.onError(function(error:FutureErrorEvent):Void {
				_assets.stop();
				_assets.clean();
				_assets = null;
				if (_released || !_waiting) return;
				_waiting = false;
				_walkButton.disabled = false;
				status("角色加载失败，" + error.error);
			});
			_assets.start();
			return;
		}
		_waiting = false;
		_walkButton.disabled = false;
		try {
			_walker = new HighlandWalker(_live, _camera, _terrain, _model, _placements);
			_walkButton.setAttribute("aria-pressed", "true");
			_walkButton.textContent = "结束试走";
			choose("navigate");
			status("点击地面自动前往，或切换到布置路障、抬高和降低工具。");
		} catch (error:Dynamic) status(Std.string(error));
	}

	private function stopWalk():Void {
		_waiting = false;
		if (_walker == null) return;
		_walker.dispose();
		_walker = null;
		if (navigationTool()) choose("raise");
		_walkButton.setAttribute("aria-pressed", "false");
		_walkButton.textContent = "角色试走";
		status("已结束试走。");
	}

	private function resizeSurface(event:js.html.Event):Void {
		element("stage").style.transform = "scale(" + (_surface.getBoundingClientRect().width / 960) + ")";
		if (_live != null) _live.scene.requestRender();
	}

	private function bindTool(id:String):Void {
		element(id).onclick = function(_:MouseEvent):Void choose(id);
	}

	private inline function navigationTool():Bool return _tool == "navigate" || _tool == "barrier" || _tool == "moveBarrier";

	private function choose(id:String):Void {
		_tool = id;
		for (key in _tools) element(key).setAttribute("aria-pressed", key == id ? "true" : "false");
		if (id == "removePrefab") status("点击预制体或其底部附近的地面，移除一个实例。");
		if (id == "barrier") status("点击地面放置红色路障，点击已有路障将其移除。");
		if (id == "moveBarrier") status("点击新位置，移动最近放置的路障。");
		if (id == "navigate") status("点击地面设置目标，使用方向键或跳跃可接管移动。");
	}

	private function reset():Void {
		if (_reader != null) _reader.abort();
		_prefab = Highland.pine();
		open(Highland.scene(_prefab));
		_templateIndex = 0;
		choose("raise");
		status("点击高地编辑高度，或选择预制体后点击放置。");
	}

	private function open(asset:SceneAsset3D, reloading:Bool = false):Void {
		if (asset.isPrefab) {
			var probe:SceneInstance3D = asset.instantiate();
			probe.dispose();
			_prefab = new Prefab3D(asset);
			_brush = _prefab;
			_templateIndex = -1;
			choose("place");
			status(_terrain == null ? "预制体已载入，点击模型表面放置。" : "预制体已载入，点击地形放置。");
			return;
		}
		var next:SceneInstance3D = asset.instantiate();
		var camera:Camera3D = next.camera;
		var brush:Prefab3D = _prefab;
		var terrain:Terrain3D = findTerrain(next.root);
		var grove:Node3D = next.getNode("grove");
		if (grove == null || grove.parent != terrain) grove = next.getNode("placements");
		try {
			if (camera == null) camera = frame(next.root);
			// 重新从已加载的实例提取模板，使后续放置继续共享本轮解码的几何和纹理。
			if (reloading && grove != null && _templateIndex >= 0 && _templateIndex < grove.numChildren)
				brush = Prefab3D.capture(grove.getChildAt(_templateIndex).getChildAt(0));
			Hxmaker.setScene3D(next.scene, camera);
		} catch (error:Dynamic) {
			next.dispose();
			throw error;
		}
		var resumeWalk:Bool = reloading && (_walker != null || _waiting);
		disposeScene();
		_live = next;
		_camera = camera;
		_terrain = terrain;
		_walkButton.disabled = terrain == null;
		_grove = grove;
		_brush = brush;
		if (!reloading) _templateIndex = -1;
		for (key in ["raise", "lower"]) cast(element(key), js.html.ButtonElement).disabled = _terrain == null;
		if (_terrain == null) choose("place");
		refreshConfigs();
		element("geometry").textContent = Std.string(asset.geometryCount);
		element("chunks").textContent = _terrain == null ? "—" : Std.string(_terrain.chunkRows * _terrain.chunkColumns);
		stats(0);
		if (reloading) status("场景已通过 JSON 重新加载。");
		if (resumeWalk) startWalk();
	}

	private function findTerrain(node:Node3D):Terrain3D {
		if (node is Terrain3D) return cast node;
		for (i in 0...node.numChildren) {
			var terrain:Terrain3D = findTerrain(node.getChildAt(i));
			if (terrain != null) return terrain;
		}
		return null;
	}

	/** 没有指定相机时，根据导入模型的世界包围盒取景。 */
	private function frame(root:Node3D):Camera3D {
		var low:Vector3D = new Vector3D(Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY);
		var high:Vector3D = new Vector3D(Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY);
		function visit(node:Node3D):Void {
			if (!node.visible) return;
			if (node is Mesh3D) {
				var bounds:Bounds3D = cast(node, Mesh3D).getWorldBounds();
				low.x = Math.min(low.x, bounds.x - bounds.halfX);
				low.y = Math.min(low.y, bounds.y - bounds.halfY);
				low.z = Math.min(low.z, bounds.z - bounds.halfZ);
				high.x = Math.max(high.x, bounds.x + bounds.halfX);
				high.y = Math.max(high.y, bounds.y + bounds.halfY);
				high.z = Math.max(high.z, bounds.z + bounds.halfZ);
			}
			for (i in 0...node.numChildren) visit(node.getChildAt(i));
		}
		visit(root);
		if (!Math.isFinite(low.x)) throw "文件中没有可取景的可见网格";
		var center:Vector3D = low.add(high);
		center.scaleBy(0.5);
		var size:Float = Math.max(0.1, high.subtract(low).length);
		var camera:Camera3D = new Camera3D();
		camera.setPosition(center.x + size, center.y + size, center.z + size);
		camera.lookAt(center);
		camera.orthographicHeight = size * 1.08;
		camera.near = size * 0.01;
		camera.far = size * 4;
		return camera;
	}

	private function edit(event:MouseEvent):Void {
		var rect:js.html.DOMRect = _surface.getBoundingClientRect();
		var x:Float = (event.clientX - rect.left) * stageWidth / rect.width;
		var y:Float = (event.clientY - rect.top) * stageHeight / rect.height;
		if (_walker != null && navigationTool()) {
			status(_walker.navigate(_camera.screenRay(x, y, stageWidth, stageHeight), _tool));
			return;
		}
		var hit:PickResult3D = _live.scene.pick(_camera, x, y, stageWidth, stageHeight);
		if (_tool == "removePrefab") {
			removePrefab(hit);
			return;
		}
		if (hit == null || (_terrain != null && (hit.mesh.parent != _terrain || !(hit.mesh is MeshChunk3D)))) {
			status(_terrain == null ? "请点击模型表面。" : "请点击地形表面。");
			return;
		}
		var inverse:Matrix3D = new Matrix3D();
		var parent:Node3D = _terrain == null ? _live.root : _terrain;
		if (_tool == "place" && _grove != null) _grove.copyWorldTo(inverse);
		else parent.copyWorldTo(inverse);
		if (!inverse.invert()) return;
		var point:Vector3D = inverse.transformVector(hit.point);
		if (_tool == "place") {
			if (_grove == null) {
				_grove = new Node3D();
				parent.addChild(_grove);
				_live.bindNode("placements", _grove);
			}
			// 用独立锚点定位，保留预制体根节点的局部变换。
			var anchor:Node3D = new Node3D();
			var placed:SceneInstance3D = _brush.instantiate(anchor);
			anchor.setPosition(point.x, point.y, point.z);
			_grove.addChild(anchor);
			try {
				if (_walker != null) _walker.attach(placed);
			} catch (error:Dynamic) {
				placed.dispose();
				_grove.removeChild(anchor);
				status("无法放置，" + Std.string(error));
				return;
			}
			_placements.push(placed);
			_templateIndex = _grove.numChildren - 1;
			refreshConfigs();
			stats(0);
			status("已放置预制体，节点与材质由本次实例独立持有。");
		} else {
			sculpt(point);
		}
		_live.scene.requestRender();
	}

	private function removePrefab(hit:PickResult3D):Void {
		if (_grove == null || hit == null) {
			status("没有选中预制体。");
			return;
		}
		var target:Node3D = hit.mesh;
		while (target != null && target.parent != _grove) target = target.parent;
		var matrix:Matrix3D = new Matrix3D();
		var best:Float = 0.8 * 0.8;
		var index:Int = -1;
		for (i in 0..._grove.numChildren) {
			var candidate:Node3D = _grove.getChildAt(i);
			if (target != null) {
				if (candidate == target) index = i;
				continue;
			}
			candidate.copyWorldTo(matrix);
			var dx:Float = hit.point.x - matrix.rawData[12], dz:Float = hit.point.z - matrix.rawData[14];
			var distance:Float = dx * dx + dz * dz;
			if (distance < best) {
				best = distance;
				index = i;
			}
		}
		if (index < 0) {
			status("请点击预制体的底部。");
			return;
		}
		var anchor:Node3D = _grove.getChildAt(index);
		var placed:SceneInstance3D = null;
		for (entry in _placements) if (entry.root.parent == anchor) {
			placed = entry;
			break;
		}
		// 往返加载后节点已经合并到场景，新增的预制体仍有自己的实例。
		if (placed == null) _live.removeInteractions(anchor);
		if (_walker != null) _walker.detach(placed);
		if (placed != null) {
			_placements.remove(placed);
			placed.dispose();
		}
		_grove.removeChild(anchor);
		if (_templateIndex == index) _templateIndex = -1;
		else if (_templateIndex > index) _templateIndex--;
		refreshConfigs();
		stats(0);
		_live.scene.requestRender();
		status("已移除所选实例及其交互配置。");
	}

	private function sculpt(point:Vector3D):Void {
		var cx:Int = Math.round(point.x / _terrain.cellSize), cz:Int = Math.round(point.z / _terrain.cellSize);
		var delta:Float = _tool == "raise" ? 0.54 : -0.54;
		for (z in (cz - 4)...(cz + 5)) {
			if (z <= 0 || z >= _terrain.rows) continue;
			for (x in (cx - 4)...(cx + 5)) {
				if (x <= 0 || x >= _terrain.columns) continue;
				var weight:Float = 1 - ((x - cx) * (x - cx) + (z - cz) * (z - cz)) / 25;
				if (weight <= 0) continue;
				var height:Float = _terrain.getHeight(x, z);
				_terrain.setHeight(x, z, Math.max(0, height + weight * weight * delta));
			}
		}
		var count:Int = _terrain.flush();
		if (_grove != null) for (i in 0..._grove.numChildren) snapToHeight(_grove.getChildAt(i));
		var lodge:Node3D = _live.getNode("lodge");
		if (lodge != null && lodge.parent == _terrain) snapToHeight(lodge);
		stats(count);
		status("本次重建 " + count + " 个地形区块。");
	}

	private function snapToHeight(node:Node3D):Void {
		var height:Null<Float> = _terrain.heightAt(node.x, node.z);
		if (height != null) node.y = height;
	}

	private function refreshConfigs():Void {
		var selected:SceneInteraction3D = _configList.selectedIndex < 0 ? null : _items[_configList.selectedIndex];
		_items.resize(0);
		_configList.textContent = "";
		for (item in _live.interactions) _items.push(item);
		for (placed in _placements) for (item in placed.interactions) _items.push(item);
		var choice:Int = -1;
		for (i in 0..._items.length) {
			var item:SceneInteraction3D = _items[i];
			var option:js.html.OptionElement = cast Browser.document.createElement("option");
			option.textContent = (i + 1) + " · " + item.key;
			_configList.appendChild(option);
			if (item == selected || (choice == -1 && item.kind != "terrain")) choice = i;
		}
		if (choice >= 0) _configList.selectedIndex = choice;
		element("interactions").textContent = Std.string(_items.length);
		_configList.disabled = _items.length == 0;
		showConfig();
	}

	private function showConfig():Void {
		var item:SceneInteraction3D = _configList.selectedIndex < 0 ? null : _items[_configList.selectedIndex];
		_configEnabled.disabled = item == null || item.kind == "terrain";
		_configEnabled.checked = item != null && item.enabled;
		if (item == null) {
			element("configInfo").textContent = "该场景没有交互配置。";
			return;
		}
		var kind:String = switch (item.kind) {
			case "terrain": "高度场";
			case "marker": "导航标记";
			case "box": "箱体";
			default: "坡道";
		};
		if (item.isTrigger) kind += "触发器";
		var point:Vector3D = item.worldPoint();
		element("configInfo").textContent = kind + " · " + item.nodeId
			+ " · X " + Math.round(point.x * 100) / 100 + " / Z " + Math.round(point.z * 100) / 100;
	}

	private function toggleConfig():Void {
		if (_configList.selectedIndex < 0) return;
		var item:SceneInteraction3D = _items[_configList.selectedIndex];
		if (item.kind == "terrain") return;
		if (_walker != null && _configEnabled.checked && _walker.occupied(item)) {
			_configEnabled.checked = false;
			status("角色占用该位置，请移开后再启用。");
			return;
		}
		item.enabled = _configEnabled.checked;
		if (_walker != null) _walker.refreshInteractions();
		status(item.key + (item.enabled ? " 已启用。" : " 已停用。"));
	}

	private function stats(count:Int):Void {
		element("rebuilt").textContent = Std.string(count);
		element("copies").textContent = _grove == null ? "—" : Std.string(_grove.numChildren);
	}

	private function loadFile():Void {
		var file:js.html.File = _file.files.item(0);
		if (file == null) return;
		_file.value = "";
		if (_reader != null) _reader.abort();
		var reader:FileReader = new FileReader();
		_reader = reader;
		reader.onload = function(_:js.html.Event):Void {
			if (_reader != reader) return;
			try {
				var asset:SceneAsset3D = SceneAsset3D.parse(cast reader.result);
				open(asset);
				if (!asset.isPrefab) status("已打开 " + file.name);
			} catch (error:Dynamic) status("导入失败，" + Std.string(error));
		};
		reader.onerror = function(_:js.html.Event):Void status("文件读取失败。");
		reader.readAsText(file);
	}

	private function download(name:String, text:String):Void {
		var url:String = URL.createObjectURL(new Blob([text], {type: "application/json"}));
		var link:js.html.AnchorElement = cast Browser.document.createElement("a");
		link.download = name;
		link.href = url;
		link.click();
		Browser.window.setTimeout(function():Void URL.revokeObjectURL(url), 1000);
	}

	private function disposeScene():Void {
		stopWalk();
		for (placed in _placements) placed.dispose();
		_placements.resize(0);
		if (_live != null) _live.dispose();
	}

	private function release(event:Event):Void {
		_released = true;
		removeEventListener(Event.REMOVED_FROM_STAGE, release);
		Browser.window.removeEventListener("resize", resizeSurface);
		_surface.removeEventListener("click", edit);
		if (_reader != null) _reader.abort();
		_file.onchange = null;
		_configList.onchange = null;
		_configEnabled.onchange = null;
		_items.resize(0);
		for (id in _tools) element(id).onclick = null;
		for (id in ["reset", "reload", "save", "template", "walk", "gate", "goMarker", "clearBarriers", "stopRoute"]) element(id).onclick = null;
		disposeScene();
		if (_assets != null) _assets.clean();
		_model = null;
	}
}
