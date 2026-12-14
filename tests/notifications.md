# Multiplayer notification checks

Install the same add-on ZIP on the server and all clients. Keep the original UsedPlus mod installed. Use a copy of the save for purchase tests.

## Routing rules

| Source | Expected recipient |
| --- | --- |
| UsedPlus transaction details and failures | The player who sent the request |
| UsedPlus repair, fluid and tire results | The player who sent the request, through the existing UsedPlus response |
| Scheduled payments, search updates, inspections and sale offers | Online members of the affected farm |
| Server maintenance warnings | The driver of the root vehicle when the server can identify the driver |
| Shop result for a UsedPlus order sent through the host | The buyer when FS25 retains the purchase data object and runs the reply locally |
| Warning during a network chainsaw cut | The player who sent the cut request |

UsedPlus can send a generic response and write details to the host HUD during the same request. The add-on sends those details to the client. It keeps the generic response if it has no corresponding detail to send. The server formats the forwarded text. The text can use the server language and currency format.

Scheduled jobs have no reliable player connection. The add-on treats their messages as farm information. It does not transfer interactive lease decisions, change permissions, or repeat an order. It cannot forward a message that UsedPlus omits on a dedicated server.

## Local checks

Run `lua tests/notifications.lua` from the repository root. Set `USEDPLUS_ROOT` to the directory that contains the original UsedPlus modDesc.xml and src directory. Run `lua tests/usedPlusNotifications.lua` to exercise the original request handlers. Use Lua 5.4 for these checks. The tests simulate FS25 services.

## In-game checks

1. Start a hosted game. Put the host and a remote player on the same farm.
2. Have the remote player buy land for cash, finance a vehicle, make a payment and cancel a search. Check each HUD. Check for one debit per transaction.
3. Check the host log for “Tracking vehicle delivery for a remote buyer” and “Sent local shop reply to the remote buyer”. The first line alone indicates that the add-on did not confirm the native reply path.
4. Have the host and a remote player order the same vehicle model. Check the recipient of each delivery notice.
5. Repeat a failed cut as the remote player. Check both HUDs. A warning that occurs after FS25 finishes the cut request has no confirmed sender.
6. Put the remote player on a different farm. Advance a month. Check that each farm sees its own payment notices.
7. Test a host purchase and a single-player purchase. Confirm that both still show local results.
