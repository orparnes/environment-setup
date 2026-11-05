# AI environment setup

This guide covers the general Copilot CLI and Claude Code setup.

1. **Pre-req:** Copilot CLI or Claude Code installed and signed in.

2. **Settings:** Merge these shared settings into `~\.copilot\settings.json` for Copilot or `~\.claude\settings.json` for Claude Code:

   ```json
   {
     "extraKnownMarketplaces": {
       "last30days-skill": {
         "source": {
           "source": "github",
           "repo": "mvanhorn/last30days-skill"
         }
       },
       "i-have-adhd": {
         "source": {
           "source": "github",
           "repo": "ayghri/i-have-adhd"
         }
       },
       "ponytail": {
         "source": {
           "source": "github",
           "repo": "DietrichGebert/ponytail"
         }
       },
       "imaman-skills": {
         "source": {
           "source": "git",
           "url": "https://github.com/orparnes/skills.git",
           "ref": "users/orparnes/shared-plugin-marketplace"
         }
       }
     },
     "enabledPlugins": {
       "i-have-adhd@i-have-adhd": true,
       "last30days@last30days-skill": true,
       "ponytail@ponytail": true,
       "imaman-skills@imaman-skills": true
     }
   }
   ```

   | Plugin | Source |
   |---|---|
   | `i-have-adhd@i-have-adhd` | [i-have-adhd](https://github.com/ayghri/i-have-adhd) |
   | `last30days@last30days-skill` | [last30days](https://github.com/mvanhorn/last30days-skill) |
   | `ponytail@ponytail` | [ponytail](https://github.com/DietrichGebert/ponytail) |
   | `imaman-skills@imaman-skills` | [imaman-skills (temporary fork)](https://github.com/orparnes/skills/tree/users/orparnes/shared-plugin-marketplace) |

   Some plugins may not support all platforms; omit entries that do not support your agent.

   For Copilot, also merge these preferences into `~\.copilot\settings.json`:

   ```json
   {
     "beep": true,
     "experimental": true,
     "logLevel": "all",
     "showReasoning": true,
     "pinnedPrompts": true,
     "theme": "github",
     "remote": "on",
     "subagents": {
       "agents": {
         "rubber-duck": {
           "autoInvoke": true
         }
       }
     },
     "footer": {
       "showAgent": true,
       "showAiUsed": true,
       "showBranch": true,
       "showCiStatus": true,
       "showCodeChanges": true,
       "showContextWindow": true,
       "showCustom": true,
       "showDirectory": true,
       "showModelEffort": true,
       "showPullRequest": true,
       "showQuota": true,
       "showSandbox": true,
       "showSchedules": true,
       "showUsername": true,
       "showYolo": true
     }
   }
   ```

3. **Plugins:** Restart your agent, open `/plugin`, and install the enabled plugins above.
   After [the marketplace PR](https://github.com/imaman/skills/pull/15) merges, change the `imaman-skills` source URL to `https://github.com/imaman/skills.git` and remove `ref`.

4. **Remark:** Any upstream plugin, agent, or skill may have its own prerequisites.
   For `last30days`, follow the upstream [setup and prerequisites](https://github.com/mvanhorn/last30days-skill#install).
   For `ponytail`, follow the upstream [platform-specific setup](https://github.com/DietrichGebert/ponytail/blob/main/INSTALL.md).
