# Adobe Acrobat / Reader et Microsoft Purview (MIP) : Correction Intune

Deux paquets Intune Remediations qui détectent et appliquent la configuration MIP d'Adobe sous `HKLM\SOFTWARE\Policies\Adobe\<produit>\DC\FeatureLockDown`.

## Quel paquet déployer

| Application installée | Clé de registre | Paquet |
|---|---|---|
| Adobe Reader 32 bits | `HKLM\SOFTWARE\Policies\Adobe\Acrobat Reader\DC\FeatureLockDown` | `remediations/adobe-reader` |
| Adobe Acrobat (Pro, Standard) | `HKLM\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown` | `remediations/adobe-acrobat` |
| Reader 64 bits (application unifiée) | `HKLM\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown` | `remediations/adobe-acrobat` |

Sur un parc mixte ou mal inventorié, affecter les deux paquets : chacun n'écrit que dans sa propre clé.

L'application unifiée 64 bits partage une seule ruche entre Reader et Acrobat. Le paquet `adobe-reader` n'est donc pas prévu pour elle, et le paquet `adobe-acrobat` couvre à la fois Acrobat et Reader 64 bits.

Vérifier un poste : si `C:\Program Files\Adobe\Acrobat DC` existe, il s'agit de la version 64 bits : utiliser `adobe-acrobat`.

## Valeurs appliquées (REG_DWORD)

| Valeur | Donnée | Effet |
|---|---|---|
| `bMIPLabelling` | 1 | Active les étiquettes de confidentialité Purview. |
| `bMIPExternalAuthAdmin` | 0 | Désactive l'authentification MIP par le navigateur externe. |
| `bSilentAuth` | 1 | Authentification silencieuse. À `0`, Adobe affiche les invites d'authentification du système. |
| `bSuppressSignOut` | 1 | Désactive l'élément de menu Aide > Se connecter / Se déconnecter. |

### Points à valider en pilote

- **`bMIPExternalAuthAdmin = 0`** : Adobe a annoncé vouloir faire de l'authentification par navigateur le mode par défaut. Tester avec vos stratégies d'accès conditionnel (conformité de l'appareil, MFA résistante à l'hameçonnage). En cas d'échec, tester la valeur `1`.
- **`bSilentAuth = 1`** : si un PDF protégé ne s'ouvre pas, Adobe recommande de tester `0`.
- **`bSuppressSignOut = 1`** : agit sur le menu du compte Adobe. La documentation ne dit pas qu'elle supprime des invites MIP. Sur Acrobat Pro sous licence nominative, vérifier que la connexion reste possible.
- **Chemin Reader** : la page MIP d'Adobe écrit `Adobe Reader\DC`, alors que ses autres documents emploient `Acrobat Reader\DC`, le chemin retenu ici. Confirmer l'effet sur un poste.

### Non inclus

`bMIPCheckPolicyOnDocSave = 1` vérifie la stratégie à l'enregistrement. Sans elle, **l'étiquetage par défaut ou obligatoire n'est pas appliqué à l'enregistrement dans Acrobat**. Pour l'ajouter, insérer la même ligne dans `$ExpectedValues` des deux scripts du paquet, et le nom dans `$Names` du script de retour arrière.

## Déploiement

Prérequis : appareils joints ou hybrides Microsoft Entra, licence donnant droit à Remediations, étiquettes publiées aux utilisateurs dans Purview.

1. Centre d'administration Intune > **Appareils > Scripts et corrections > Créer un package de script**.
2. Téléverser `Detect-AdobeMip.ps1` (détection) et `Remediate-AdobeMip.ps1` (correction).
3. Paramètres :

   | Paramètre | Valeur |
   |---|---|
   | Exécuter avec les informations d'identification de l'utilisateur connecté | Non |
   | Appliquer la vérification de signature du script | Non, ou Oui si vos scripts sont signés |
   | Exécuter dans PowerShell 64 bits | Oui |

4. Affecter à un groupe pilote, avec une fréquence quotidienne, puis élargir.

## Validation sur un poste pilote

1. Fermer puis rouvrir Acrobat / Reader.
2. Vérifier les valeurs :

   ```powershell
   Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Adobe\Acrobat Reader\DC\FeatureLockDown' |
     Select-Object bMIPLabelling, bMIPExternalAuthAdmin, bSilentAuth, bSuppressSignOut
   ```

   Pour Acrobat ou Reader 64 bits, remplacer `Acrobat Reader` par `Adobe Acrobat`.
3. Ouvrir un PDF étiqueté et chiffré avec un utilisateur autorisé, puis avec un utilisateur non autorisé.
4. Dans Intune, le poste doit passer à « Problème corrigé », puis à « Sans problème » au cycle suivant.

## Retour arrière

Retirer d'abord l'affectation Intune, sinon les valeurs seront réappliquées. Exécuter ensuite `rollback/Remove-AdobeMip.ps1` en administrateur (`-WhatIf` pour simuler). Seules les quatre valeurs sont supprimées, sur les deux chemins, même si une autre stratégie (GPO) les avait posées.

## Tests

```powershell
./tests/Test-Scripts.ps1                 # registre simulé, aucune écriture
./tests/Test-Scripts.ps1 -RealRegistry   # registre réel : machine jetable seulement
```

Le flux GitHub Actions exécute PSScriptAnalyzer et ces deux séries à chaque push sur `main` et à chaque pull request. Les scripts restent en ASCII pour convenir à Windows PowerShell 5.1 et à l'option de signature, qui exige UTF-8 sans BOM.

## Références

- [Adobe : Microsoft Purview Information Protection dans Acrobat](https://helpx.adobe.com/enterprise/kb/mpip-support-acrobat.html)
- [Adobe : dépannage des fichiers MIP (`bSilentAuth`)](https://helpx.adobe.com/mena_en/acrobat/kb/troubleshoot-issues-with-mip-files.html)
- [Adobe : référence des préférences Windows](https://www.adobe.com/go/etk-pref-ref_fi)
- [Adobe : installateur unifié 64 bits](https://www.adobe.com/devnet-docs/acrobatetk/tools/DesktopDeployment/singleinstaller.html)
- [Microsoft : Remediations](https://learn.microsoft.com/en-us/mem/analytics/remediations)
