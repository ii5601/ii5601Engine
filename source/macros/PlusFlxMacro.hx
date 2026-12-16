package macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

class PlusFlxMacro
{
	public static macro function buildFlxBasic():Array<Field>
	{
		var fields:Array<Field> = Context.getBuildFields();
		if (!hasField(fields, "zIndex"))
		{
			fields.push({
				name: "zIndex",
				access: [APublic],
				kind: FVar(macro :Int, macro $v{0}),
				pos: Context.currentPos()
			});
		}
		return fields;
	}

	/**
	 * The flixel forks used by this engine already ship a public
	 * `getCamerasLegacy()`/`drawDebugOnCamera()` API, so these shims are only
	 * injected when the compiled flixel version is missing them.
	 */
	public static macro function buildFlxSprite():Array<Field>
	{
		var fields:Array<Field> = Context.getBuildFields();
		if (!hasField(fields, "getCamerasLegacy") && !hasInheritedField("getCamerasLegacy"))
		{
			fields.push({
				name: "getCamerasLegacy",
				access: [APublic],
				kind: FFun({
					args: [],
					ret: macro :Array<flixel.FlxCamera>,
					expr: macro return cameras
				}),
				pos: Context.currentPos()
			});
		}
		return fields;
	}

	public static macro function buildFlxPath():Array<Field>
	{
		var fields:Array<Field> = Context.getBuildFields();
		if (!hasField(fields, "drawDebugOnCamera") && !hasInheritedField("drawDebugOnCamera"))
		{
			var body:Expr = if (Context.defined("FLX_DEBUG")) macro drawDebug(camera) else macro {};
			fields.push({
				name: "drawDebugOnCamera",
				access: [APublic],
				kind: FFun({
					args: [{name: "camera", type: macro :flixel.FlxCamera}],
					ret: macro :Void,
					expr: body
				}),
				pos: Context.currentPos()
			});
		}
		return fields;
	}

	static function hasField(fields:Array<Field>, name:String):Bool
	{
		for (field in fields)
			if (field.name == name)
				return true;
		return false;
	}

	/** Checks the superclass chain, so injected compatibility fields can be marked `override`. */
	static function hasInheritedField(name:String):Bool
	{
		var local = Context.getLocalClass();
		if (local == null)
			return false;
		var current = local.get();
		if (current == null)
			return false;

		var parent = current.superClass;
		while (parent != null)
		{
			var parentType = parent.t.get();
			if (parentType == null)
				return false;
			for (field in parentType.fields.get())
				if (field.name == name)
					return true;
			parent = parentType.superClass;
		}
		return false;
	}
}
#end
