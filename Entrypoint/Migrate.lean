import Config.PddConfig
import PddPersist.Migrate

def Bookshelf.runMigration {plan : PddPersist.DeploymentPlan Bookshelf.Config.pdd_persist_config}
    (update : PddPersist.Migrate plan) := PddPersist.Migrate.run update
