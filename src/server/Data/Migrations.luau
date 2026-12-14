--!strict
-- migrations[n] upgrades a save from schema version n to n + 1 (in place).
-- Add an entry here whenever DataConfig.SchemaVersion is bumped.

local Migrations = {}

local migrations: { [number]: (data: any) -> () } = {
	-- [1] = function(data) -- v1 -> v2
	-- 	data.NewField = data.NewField or 0
	-- end,
}

function Migrations.Run(data: any, targetVersion: number)
	local version = data.SchemaVersion
	if type(version) ~= "number" then
		version = 1
	end
	if version > targetVersion then
		error(string.format("Save schema v%d is newer than this server (v%d)", version, targetVersion))
	end
	while version < targetVersion do
		local migrate = migrations[version]
		if not migrate then
			error(string.format("Missing migration from schema v%d", version))
		end
		migrate(data)
		version += 1
		data.SchemaVersion = version
	end
end

return Migrations
