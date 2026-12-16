package backend;

/** Metadata and resolved file paths for an installed resource pack. */
class ResourcePack
{
	public var id:String = '';
	public var name:String = '';
	public var description:String = '';
	public var version:String = '1.0.0';
	public var dir:String = '';

	/** Virtual resource path -> pack-relative file path. */
	public var overrides:Map<String, String> = new Map();

	public function new()
	{
	}

	public function getLabel():String
	{
		return name.length > 0 ? name : id;
	}
}
