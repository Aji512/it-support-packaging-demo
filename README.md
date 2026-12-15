# it-support-packaging-demo

Dépôt de **démonstration** pour tester la centralisation des scripts IT Support dans GitHub.
Tout le contenu est **fictif ou générique** : aucun script, chemin ou secret Ivalua.

## Le principe

| Où | Quoi |
| --- | --- |
| **GitHub** (ce dépôt) | Les scripts : install, uninstall, detect, remédiations, et une fiche `app.json` par appli |
| **Partage réseau** | Les installeurs (`.msi`, `.exe`) et les `.intunewin` générés |
| **Intune** | Le package uploadé et le script de détection |

GitHub garde la recette, le partage garde les ingrédients.

## Arborescence

```text
apps/
  demo-7zip/
    app.json        fiche : nom, version, nom du fichier installeur, empreinte
    install.ps1     lance l'installeur en silencieux
    uninstall.ps1
    detect.ps1      collé dans Intune comme règle de détection
intune/
  remediations/
    demo-disable-mdns/
      detect.ps1
      remediate.ps1
tools/
  Test-Repository.ps1   contrôles automatiques (lancés à chaque pull request)
  Publish-Package.ps1   assemble scripts validés + installeur, puis crée le .intunewin
.github/
  workflows/ci.yml      lance les contrôles
  CODEOWNERS            qui doit relire
  pull_request_template.md
```

## Mettre à jour une appli

1. Déposer le nouvel installeur sur le partage, dans `<appli>\<version>\`.
2. Dans GitHub, créer une branche, puis modifier `app.json` (version, nom du fichier) et, si besoin, `install.ps1` et `detect.ps1`.
3. Ouvrir une pull request. Les contrôles automatiques se lancent.
4. Un collègue relit et valide. La branche est fusionnée dans `main`.
5. Lancer `tools/Publish-Package.ps1` depuis `main` : il assemble les scripts validés et l'installeur, puis crée le `.intunewin`.
6. Uploader le `.intunewin` dans Intune (manuel pour l'instant).

## Règles

- Jamais d'installeur, de `.intunewin`, de clé ni de mot de passe dans ce dépôt.
- Personne ne pousse directement sur `main` : tout passe par une pull request.
- On ne publie que depuis `main`.
