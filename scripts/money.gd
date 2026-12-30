class_name Money
## How an amount of money is written.


## Like $800 or $1,000.
static func write(amount: int) -> String:
	if amount < 1000:
		return "$%d" % amount
	return "$%d,%03d" % [amount / 1000, amount % 1000]
