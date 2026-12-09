## Station skeleton: only the supply part touched by HW5 Part B design review #1.
##
## Station stays the only entry to the supply stock (SDS D1). Facilities,
## building, repair and integrity are not implemented yet.
class_name Station
extends RefCounted

var _stock: SupplyStock


## Creates a station with [param initial_supply] units (FR-STN-21: 10 at the
## start of a run, read from the config file by the caller).
func _init(initial_supply: int) -> void:
	_stock = SupplyStock.new(initial_supply)


## Reserves [param amount] units for a BUILD or EAT task. Returns the
## reservation, or null when there is not enough available supply.
func reserveSupply(amount: int) -> SupplyReservation:
	return _stock.reserve(amount)


## Settles [param reservation] by spending it. False when already settled.
func consumeSupply(reservation: SupplyReservation) -> bool:
	return _stock.consume(reservation)


## Settles [param reservation] by giving it back. False when already settled.
func releaseSupply(reservation: SupplyReservation) -> bool:
	return _stock.release(reservation)


## Supply as {total: F, reserved: R, available: A}.
func getSupply() -> Dictionary:
	return {"total": _stock.total, "reserved": _stock.reserved, "available": _stock.available()}
