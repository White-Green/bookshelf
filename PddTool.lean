import Config.PddConfig
import PddCore.Command

def main := PddCore.Command.dispatch (PddHttp.project Bookshelf.Config.pdd_config "bookshelf")
