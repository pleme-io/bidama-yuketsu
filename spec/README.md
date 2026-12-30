# The spec of bidama-yuketsu

🟢 **This project is developed here.** Change the spec first. Then bring the code to agree.

```mermaid
flowchart LR
  you([you and an agent talk]) --> spec["spec/shiyou<br/>promises · owed"]
  spec --> check{"spec/check.b<br/>do they agree?"}
  code["bidamas · tests"] --> check
  check -->|yes| done([build the next thing owed])
  check -->|no| you
```

| Step | Do | Proof |
|---|---|---|
| 1 | `blue test spec/check.b`. If a line is printed, settle it first | `the spec and the code agree` |
| 2 | Edit [`shiyou/shiyou.b`](shiyou/shiyou.b) | its own tests |
| 3 | Write the code, with a test named as the spec names it | step 1 again |

| The spec says | Told when |
|---|---|
| `promises` | no test has the name |
| `owed` | a test already pays it, or it waits for one that is not owed before it |

⚠️ A line from the check is a question for the operator. Never edit one side only to silence it.
⚠️ A held promise means a test has that name. It does not mean the test is good.

Worked example: [engenho/spec](https://github.com/pleme-io/engenho/tree/main/spec)
