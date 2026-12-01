import asyncio
import logging
import math
import os
import random
import time

from asyncua import Server, ua


ENDPOINT = os.getenv(
    "OPC_ENDPOINT",
    "opc.tcp://192.168.56.150:4840/industrial/"
)

NAMESPACE = "urn:cognite-lab:industrial"

UPDATE_INTERVAL = float(
    os.getenv("OPC_UPDATE_INTERVAL", "2")
)

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s"
)

logger = logging.getLogger("opc-simulator")


EQUIPMENT = {
    "Pump-01": {
        "Temperature": 75.0,
        "Pressure": 120.0,
        "Flow": 45.0,
        "Vibration": 2.5,
        "Running": True,
    },
    "Pump-02": {
        "Temperature": 68.0,
        "Pressure": 110.0,
        "Flow": 38.0,
        "Vibration": 1.8,
        "Running": True,
    },
    "Tank-01": {
        "Level": 65.0,
        "Temperature": 32.0,
        "Pressure": 1.2,
    },
    "Compressor-01": {
        "Temperature": 85.0,
        "Pressure": 150.0,
        "RPM": 1800.0,
        "Running": True,
    },
}


async def main():

    server = Server()

    await server.init()

    server.set_endpoint(ENDPOINT)

    server.set_server_name(
        "Cognite Industrial DevOps Lab"
    )

    # Sem criptografia, exclusivamente para o lab.
    server.set_security_policy([
        ua.SecurityPolicyType.NoSecurity
    ])

    namespace = await server.register_namespace(
        NAMESPACE
    )

    platform = await server.nodes.objects.add_object(
        ua.NodeId("Platform-01", namespace),
        "Platform-01"
    )

    variables = {}

    for equipment, measurements in EQUIPMENT.items():

        equipment_node = await platform.add_object(
            ua.NodeId(equipment, namespace),
            equipment
        )

        for name, initial_value in measurements.items():

            node_id = f"{equipment}.{name}"

            variable = await equipment_node.add_variable(
                ua.NodeId(node_id, namespace),
                name,
                initial_value
            )

            variables[node_id] = (
                variable,
                initial_value
            )

            logger.info(
                "Created node: %s",
                variable.nodeid
            )

    logger.info("Endpoint: %s", ENDPOINT)
    logger.info("Namespace: %s", NAMESPACE)
    logger.info("Namespace index: %s", namespace)

    started = time.monotonic()

    async with server:

        logger.info("OPC UA server started")

        while True:

            elapsed = time.monotonic() - started

            for name, (node, baseline) in variables.items():

                if isinstance(baseline, bool):
                    value = baseline

                else:
                    variation = (
                        math.sin(elapsed / 30)
                        * baseline
                        * 0.05
                    )

                    noise = random.uniform(
                        -baseline * 0.02,
                        baseline * 0.02
                    )

                    value = round(
                        baseline + variation + noise,
                        2
                    )

                    if name.endswith(".Level"):
                        value = max(
                            0.0,
                            min(100.0, value)
                        )

                await node.write_value(value)

            await asyncio.sleep(UPDATE_INTERVAL)


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        logger.info("OPC UA server stopped")