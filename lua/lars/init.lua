require("lars.autocommands")
require("lars.compiler")
require("lars.keymap")
require("lars.options")
require("lars.plugin-load")
-- SmartArgs (frontend for the VS "Smart Command Line Args" extension) is
-- tied to one solution and its checkout location, so it is opt-in per PC:
-- machines that use it declare it in gitignored lua/lars/local.lua, e.g.
--   return { smartargs = {
--     args_file = 'C:/git/DentalCADWithDentalBase.args.json',
--     sln_name = 'DentalCADWithDentalBase.sln',
--     apply_project = 'DentalCADApp.csproj',
--     apply_profile = 'DentalCADApp',
--   } }
local ok, local_cfg = pcall(require, 'lars.local')
if ok and type(local_cfg) == 'table' and local_cfg.smartargs then
    require('lars.smartargs').setup(local_cfg.smartargs)
end
require("vim._core.ui2").enable()
