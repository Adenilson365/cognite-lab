import asyncio
import os

from asyncua import Client, ua


ENDPOINT = os.getenv(
    "OPC_ENDPOINT",
    "opc.tcp://192.168.56.150:4840/industrial/"
)

NAMESPACE = "urn:cognite-lab:industrial"


async def main():

    async with Client(url=ENDPOINT) as client:

        namespace = await client.get_namespace_index(
            NAMESPACE
        )

        temperature = client.get_node(
            ua.NodeId(
                "Pump-01.Temperature",
                namespace
            )
        )

        pressure = client.get_node(
            ua.NodeId(
                "Pump-01.Pressure",
                namespace
            )
        )

        flow = client.get_node(
            ua.NodeId(
                "Pump-01.Flow",
                namespace
            )
        )

        print("Connected to OPC UA Server")

        while True:

            print(
                f"Temperature: {await temperature.read_value()} °C | "
                f"Pressure: {await pressure.read_value()} bar | "
                f"Flow: {await flow.read_value()} m³/h"
            )

            await asyncio.sleep(2)


if __name__ == "__main__":
    asyncio.run(main())