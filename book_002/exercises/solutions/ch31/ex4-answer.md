# Chapter 31, exercise 4: a disclosure report

Facts given in the exercise (fictional): AcmeNode firmware 2.1, bought by me (a retail unit), tested only on my own bench network; on 9 March the node accepts an unauthenticated `reboot` message on its management port and restarts; no data is read or changed; the vendor has a `security@` address on its web site and a published disclosure policy of 90 days; I propose to publish a class-level description (not the message format) after the fix or at day 90, whichever is later, if the vendor agrees.

# Vulnerability report: AcmeNode firmware 2.1

## 1. Summary
The management port of AcmeNode 2.1 accepts a `reboot` request without any authentication. Anyone who can reach the port can restart the device. I found no way to read or change data with this request. I consider it a medium-severity availability problem on networks where the port is reachable.

## 2. Affected product
AcmeNode, firmware 2.1, a retail unit I bought. I did not copy, modify or redistribute the firmware.

## 3. Authorization and scope
Tested on one device that I own, on a private bench network with no other hosts. No other system, account or network was accessed.

## 4. How to reproduce
1. Power the device on a network where only the tester's computer is present.
2. From the computer, send the device's management port the request described in the attached `repro.txt` (the smallest message that triggers the restart; it contains no code).
3. Observed: the device restarts within seconds. Expected: a refusal, or a request for credentials.

## 5. What I did not do
I did not send the request to any device I do not own. I kept no data from the device other than the observation above. I did not look for other problems beyond confirming this one. I have not told anyone else and will not publish before we agree.

## 6. Suggested fix or mitigation
Require authentication for management requests; until then, do not expose the port to untrusted networks.

## 7. Timeline
| date | event |
|---|---|
| 9 March | found |
| 10 March | this report sent to the vendor's security address |
| 17 March | acknowledgement requested by |
| day 90 after the report, or the fix if later | proposed public disclosure of the class of problem, not of the message format |

## 8. Contact and credit
A reply address of the tester (private). Credit by name is welcome but not required.
