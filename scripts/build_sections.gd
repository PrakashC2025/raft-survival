extends RefCounted
## Build menu sections. To add a piece to a section, add one line to PIECE_SECTION.
## A piece that is not listed appears under STRUCTURE.
## [id, title, picture item]
const SECTIONS := [
	["STRUCTURE","Structure","Wall"], ["HOUSE","House","Door"], ["WATER","Water & Food","Bonfire"],
	["POWER","Power & Light","WindGenerator"], ["GARDEN","Garden","PlanterPot"], ["STORAGE","Storage & Tools","StorageBox"]
]
const PIECE_SECTION := {
	"Foundation":"STRUCTURE","Wall":"STRUCTURE","HalfWall":"STRUCTURE","Roof":"STRUCTURE","Stairs":"STRUCTURE","Door":"STRUCTURE","Window":"STRUCTURE",
	"ModernFloor":"HOUSE","ModernWall":"HOUSE","GlassWall":"HOUSE","ModernDoor":"HOUSE","ModernRoof":"HOUSE","ModernStairs":"HOUSE","BunkerHatch":"HOUSE","BunkerRoom":"HOUSE",
	"Bonfire":"WATER","CookingSetup":"WATER","RainCollector":"WATER","SandFilter":"WATER","WaterPurifier":"WATER","ElectricPurifier":"WATER","FishingNet":"WATER","WaterTank":"WATER",
	"WindGenerator":"POWER","ElectricLamp":"POWER","WallTorch":"POWER","RescueRadio":"POWER",
	"PlanterPot":"GARDEN","PlanterBox":"GARDEN","TreePot":"GARDEN","SeedDryingTray":"GARDEN",
	"StorageBox":"STORAGE","CargoCrate":"STORAGE","BoatWorkshop":"STORAGE"
}
static func section_of(piece: String) -> String:
	return str(PIECE_SECTION.get(piece,"STRUCTURE"))
