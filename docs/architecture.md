# Spécifications d'Architecture - BOUTIQUE PRO

## 1. Périmètre fonctionnel
- **Espace Client** : Inscription, connexion, catalogue, commande en ligne, historique d'achats.
- **Espace Administrateur (Max 5 actifs)** : Caisse POS, gestion des stocks, gestion des articles, tableau de bord financier, génération de reçus PDF, journal d'audit.

## 2. Matrice des Rôles et Droits
| Fonctionnalité | Rôle Visiteur | Rôle Client | Rôle Administrateur |
|---|---|---|---|
| Consulter le catalogue | Oui | Oui | Oui |
| Commander des articles | Non | Oui | Oui (via caisse) |
| Voir les prix d'achat | Non | Non | Oui |
| Modifier les stocks | Non | Non | Oui |
| Créer un autre admin | Non | Non | Super Admin uniquement |
| Consulter l'audit global| Non | Non | Oui |

## 3. Formules comptables de rentabilité
- **Chiffre d'affaires brut (CA)** = Somme des prix de vente des articles vendus.
- **Coût des marchandises vendues (COGS)** = Somme des (coûts d'achat unitaires à l'instant de la vente × quantités).
- **Bénéfice brut** = CA - COGS.
- **Bénéfice net** = Bénéfice brut - Dépenses opérationnelles enregistrées.
